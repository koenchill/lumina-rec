"""Import torch before pandas/mlflow: on Windows the reverse order fails with
WinError 1114 (c10.dll initialization). Harmless on Linux/macOS."""

import torch  # noqa: F401
