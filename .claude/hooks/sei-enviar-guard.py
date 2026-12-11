#!/usr/bin/env python3
"""PreToolUse hook para mcp__<servidor>__sei_enviar_processo.

Antes de o Claude enviar (tramitar) um processo no SEI, consulta o SEI de verdade:
lê a caixa da unidade, acha o processo e confere em `dadosAbertura` se a unidade de
destino já tem o processo aberto. Se tiver, ou se não der para verificar, devolve
permissionDecision "ask": o Claude Code para e pergunta ao usuário, mostrando o motivo.
Se o destino está livre, não imprime nada e o fluxo normal segue.

Configuração, sem nada fixo no código:
- servidor MCP: tirado de tool_name ("mcp__<servidor>__sei_enviar_processo");
- launcher: o "command" desse servidor em ~/.claude.json;
- SEI_URL e SEI_ORGAO: variáveis de ambiente ou as linhas "export SEI_URL=..." do launcher;
- usuário e senha: SEI_USUARIO/SEI_SENHA no ambiente ou os itens do keyring que o
  launcher consulta ("SEI_USUARIO=...keyring <servico>", "SEI_SENHA=...keyring <servico>").
"""
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request
from dataclasses import dataclass
from http.client import HTTPResponse
from pathlib import Path
from typing import cast

TIMEOUT = 15
PAGE = 200
MAX_PAGES = 10


class ConfigError(Exception):
    """Falta configuração para falar com o SEI."""


class SeiApiError(Exception):
    """O SEI respondeu sem sucesso."""


@dataclass(frozen=True)
class SeiConfig:
    url: str
    orgao: str
    usuario: str
    senha: str


def launcher_text(server: str) -> str:
    claude_json = cast(dict[str, object], json.loads((Path.home() / ".claude.json").read_text()))
    servers = cast(dict[str, dict[str, object]], claude_json.get("mcpServers", {}))
    command = servers.get(server, {}).get("command")
    if not isinstance(command, str):
        raise ConfigError(f"servidor MCP {server!r} sem 'command' em ~/.claude.json")
    return Path(command).expanduser().read_text()


def keyring(service: str) -> str:
    result = subprocess.run(["secret-tool", "lookup", "service", service],
                            capture_output=True, text=True, timeout=TIMEOUT, check=True)
    if not result.stdout:
        raise ConfigError(f"item do keyring service={service} vazio")
    return result.stdout


def from_launcher(text: str, pattern: str, what: str) -> str:
    match = re.search(pattern, text)
    if not match:
        raise ConfigError(f"não achei {what} no launcher do MCP")
    return match.group(1)


def load_config(server: str) -> SeiConfig:
    env = os.environ
    text = "" if all(k in env for k in ("SEI_URL", "SEI_USUARIO", "SEI_SENHA")) else launcher_text(server)
    url = env.get("SEI_URL") or from_launcher(text, r'SEI_URL="?([^"\s]+)', "SEI_URL")
    orgao = env.get("SEI_ORGAO") or from_launcher(text, r'SEI_ORGAO="?([^"\s]+)', "SEI_ORGAO")
    usuario = env.get("SEI_USUARIO") or keyring(from_launcher(text, r"SEI_USUARIO=.*?keyring ([\w.-]+)", "o keyring do usuário"))
    senha = env.get("SEI_SENHA") or keyring(from_launcher(text, r"SEI_SENHA=.*?keyring ([\w.-]+)", "o keyring da senha"))
    return SeiConfig(url.rstrip("/"), orgao, usuario, senha)


def call(request: urllib.request.Request) -> dict[str, object]:
    with cast(HTTPResponse, urllib.request.urlopen(request, timeout=TIMEOUT)) as resp:
        body = cast(dict[str, object], json.loads(resp.read()))
    if not body.get("sucesso"):
        raise SeiApiError(str(body.get("mensagem")))
    return body


def login(cfg: SeiConfig) -> str:
    form = urllib.parse.urlencode({"usuario": cfg.usuario, "senha": cfg.senha,
                                   "orgao": cfg.orgao, "contexto": ""}).encode()
    body = call(urllib.request.Request(f"{cfg.url}/autenticar", data=form, method="POST"))
    return str(cast(dict[str, object], body["data"])["token"])


def digits(protocolo: str) -> str:
    return re.sub(r"\D", "", protocolo)


def find_in_inbox(cfg: SeiConfig, token: str, protocolo: str) -> dict[str, object] | None:
    """Percorre a caixa da unidade do login até achar o processo."""
    wanted = digits(protocolo)
    for page in range(MAX_PAGES):
        query = urllib.parse.urlencode({"limit": PAGE, "start": page})
        body = call(urllib.request.Request(f"{cfg.url}/processo/listar?{query}", headers={"token": token}))
        items = cast(list[dict[str, object]], body.get("data") or [])
        for item in items:
            attrs = cast(dict[str, object], item.get("atributos", {}))
            if digits(str(attrs.get("numero", ""))) == wanted:
                return attrs
        if len(items) < PAGE:
            return None
    return None


def open_units(attrs: dict[str, object]) -> list[tuple[str, str, str]]:
    """(id, sigla, rótulo com atribuição) de cada unidade onde o processo está aberto."""
    abertura = cast(dict[str, object], attrs.get("dadosAbertura") or {})
    unidades = cast(list[dict[str, str]], abertura.get("unidades") or [])
    lista = cast(list[dict[str, str]], abertura.get("lista") or [])
    labels = [entry.get("sigla", "") for entry in lista]
    result: list[tuple[str, str, str]] = []
    for index, unidade in enumerate(unidades):
        label = labels[index] if index < len(labels) else unidade.get("nome", "")
        result.append((unidade.get("id", ""), unidade.get("nome", ""), label))
    return result


def already_open(destinos: str, units: list[tuple[str, str, str]]) -> list[str]:
    wanted = {d.strip().casefold() for d in destinos.split(",") if d.strip()}
    return [label for uid, sigla, label in units if uid.casefold() in wanted or sigla.casefold() in wanted]


def ask(reason: str) -> None:
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "ask",
        "permissionDecisionReason": reason,
    }}, ensure_ascii=False))


def check(server: str, protocolo: str, destinos: str) -> str | None:
    """Devolve o motivo para perguntar ao usuário, ou None se o envio pode seguir."""
    cfg = load_config(server)
    attrs = find_in_inbox(cfg, login(cfg), protocolo)
    if attrs is None:
        return (f"Verificação antes de enviar: não achei o processo {protocolo} na caixa da unidade "
                "padrão do login. Não deu para conferir se ele já está no destino.")
    units = open_units(attrs)
    repeated = already_open(destinos, units)
    if not repeated:
        return None
    todas = ", ".join(label for _, _, label in units)
    return (f"O processo {protocolo} já está aberto em {', '.join(repeated)}. "
            f"Parece que já foi enviado. Unidades com o processo aberto agora: {todas}. "
            "Confirme só se quiser reenviar mesmo assim.")


def main() -> None:
    payload = cast(dict[str, object], json.load(sys.stdin))
    tool_input = cast(dict[str, str], payload.get("tool_input") or {})
    server = str(payload.get("tool_name", "")).split("__")[1]
    protocolo = tool_input.get("numero_processo", "")
    destinos = tool_input.get("unidades_destino", "")
    try:
        reason = check(server, protocolo, destinos)
    except (ConfigError, SeiApiError, urllib.error.URLError, TimeoutError,
            subprocess.SubprocessError, OSError, KeyError, ValueError) as err:
        reason = f"Verificação antes de enviar falhou ({type(err).__name__}: {err}). Não deu para conferir se o processo já está no destino."
    if reason:
        ask(reason)


if __name__ == "__main__":
    main()
