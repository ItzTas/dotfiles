---
paths:
  - "**/*.sql"
---

# SQL code style

Rules specific to SQL, on top of my general code style rules. They also apply to SQL written
inside another language's files (migrations in code, query builders, embedded schema strings).

## Columns with a fixed set of values

- **Don't restrict a column to a list of values with an inline `CHECK`.** No
  `category text NOT NULL CHECK (category IN ('open', 'active', 'done', 'dropped'))`. Use one of
  these instead:

  - **A seeded table** referenced by a foreign key.
  - **A `DOMAIN`.**
  - **An `ENUM` type.**

  ```sql
  -- Instead of the CHECK, e.g. a seeded table + foreign key
  CREATE TABLE status_categories (
    name text PRIMARY KEY
  );

  INSERT INTO status_categories (name) VALUES ('open'), ('active'), ('done'), ('dropped');

  CREATE TABLE statuses (
    id uuid PRIMARY KEY,
    category text NOT NULL REFERENCES status_categories (name)
  );

  -- Avoid: the allowed values hidden in an inline CHECK
  CREATE TABLE statuses (
    id uuid PRIMARY KEY,
    category text NOT NULL CHECK (category IN ('open', 'active', 'done', 'dropped'))
  );
  ```
