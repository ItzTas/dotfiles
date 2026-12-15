use std::{env, error::Error, fs, path::Path, process::ExitCode};

use wl_clipboard_rs::copy::{MimeSource, MimeType, Options, Source};

fn copy_file(path: &Path) -> Result<(), Box<dyn Error>> {
    let path = fs::canonicalize(path)?;
    let bytes = fs::read(&path)?;
    let text = path.to_str().ok_or("path is not valid UTF-8")?;

    let mut options = Options::new();
    options.foreground(true);
    options.copy_multi(vec![
        MimeSource {
            source: Source::Bytes(bytes.into()),
            mime_type: MimeType::Autodetect,
        },
        MimeSource {
            source: Source::Bytes(text.as_bytes().into()),
            mime_type: MimeType::Text,
        },
    ])?;
    Ok(())
}

fn main() -> ExitCode {
    let Some(path) = env::args_os().nth(1) else {
        eprintln!("usage: wl-copy-file <path>");
        return ExitCode::FAILURE;
    };
    if let Err(error) = copy_file(Path::new(&path)) {
        eprintln!("wl-copy-file: {error}");
        return ExitCode::FAILURE;
    }
    ExitCode::SUCCESS
}
