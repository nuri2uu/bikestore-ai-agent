"""Allows only a single read-only SELECT statement.

The SQL comes from a language model or from the browser, so it is never trusted.
This is the first line of defence. The second one is a database login that has
only the db_datareader role (see README).
"""

import re

FORBIDDEN = {
    "ALTER", "BACKUP", "BEGIN", "BULK", "COMMIT", "CREATE", "DBCC", "DECLARE",
    "DELETE", "DENY", "DROP", "EXEC", "EXECUTE", "GRANT", "INSERT", "INTO",
    "KILL", "MERGE", "OPENDATASOURCE", "OPENQUERY", "OPENROWSET", "RECONFIGURE",
    "RESTORE", "REVOKE", "ROLLBACK", "SET", "SHUTDOWN", "TRUNCATE", "UPDATE",
    "USE", "WAITFOR",
}

# Text inside these is data or a name, not a command: 'text', [name], "name", -- comment
NOT_CODE = re.compile(
    r"""'(?:[^']|'')*'|\[(?:[^\]]|\]\])*\]|"(?:[^"]|"")*"|--[^\n]*"""
)


class UnsafeQueryError(ValueError):
    pass


def ensure_read_only(query: str) -> str:
    """Return the query without a trailing semicolon, or raise UnsafeQueryError."""
    query = query.replace("\r\n", "\n").strip().rstrip(";").rstrip()
    if "\r" in query or "/*" in query:
        raise UnsafeQueryError("Block comments are not allowed")

    code = NOT_CODE.sub(" ", query)

    if ";" in code:
        raise UnsafeQueryError("Only one statement is allowed")
    if not re.match(r"\s*(SELECT|WITH)\b", code, re.IGNORECASE):
        raise UnsafeQueryError("Only SELECT queries are allowed")

    found = FORBIDDEN & {word.upper() for word in re.findall(r"\w+", code)}
    if found:
        raise UnsafeQueryError(f"Forbidden keyword: {', '.join(sorted(found))}")
    return query
