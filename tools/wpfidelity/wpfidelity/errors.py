"""Exit codes and the tool-error type shared by every command."""
from __future__ import annotations

EXIT_OK = 0
EXIT_FIDELITY = 1
EXIT_TOOL = 2


class ToolError(Exception):
    """A tool or environment problem. Always maps to exit code 2.

    `code` is a stable snake_case identifier an agent can branch on;
    `details` carries machine-readable context (paths, stderr tails).
    """

    def __init__(self, code: str, message: str, **details):
        super().__init__(message)
        self.code = code
        self.message = message
        self.details = details

    def to_json(self) -> dict:
        out = {'code': self.code, 'message': self.message}
        if self.details:
            out['details'] = self.details
        return out
