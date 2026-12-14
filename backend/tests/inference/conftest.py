"""Hermetic mode for the inference API tests.

The inference app loads the approved model at import time by downloading it from
MLflow/MinIO. CI has neither, so when ``LUMINA_HERMETIC_TESTS=true`` this module
builds a tiny but real model artifact set in a temp directory (model weights,
mappings, movie metadata, metadata JSON and a valid SHA256 manifest) and swaps
only the MLflow download for a local directory lookup.

Everything downstream (checksum check, manifest validation, ``torch.load``, the
endpoints) still runs for real.

This must run before ``services.inference.app.main`` is imported, which is why
it lives in a conftest (loaded before test modules are collected). Without the
flag nothing here has any effect, so local runs against the Docker stack keep
using the real approved model.
"""

import atexit
import hashlib
import json
import os
import shutil
import tempfile
from pathlib import Path

import torch  # noqa: F401  (import torch before pandas/mlflow; see ../conftest.py)

HERMETIC_FLAG = "LUMINA_HERMETIC_TESTS"

MODEL_NAME = "lumina-rec-movielens-mf"
MODEL_VERSION = "0.2.0"
RUN_ID = "hermetic-test-run"
ARTIFACT_PATH = "approved_model"

# (movie_id, title, genres). Movie 1 mirrors the real MovieLens row the tests assert on.
MOVIES = [
    (1, "Toy Story (1995)", "Adventure|Animation|Children|Comedy|Fantasy"),
    (2, "Jumanji (1995)", "Adventure|Children|Fantasy"),
    (3, "Grumpier Old Men (1995)", "Comedy|Romance"),
    (4, "Waiting to Exhale (1995)", "Comedy|Drama|Romance"),
    (5, "Father of the Bride Part II (1995)", "Comedy"),
    (6, "Heat (1995)", "Action|Crime|Thriller"),
    (7, "Sabrina (1995)", "Comedy|Romance"),
    (8, "Tom and Huck (1995)", "Adventure|Children"),
    (9, "Sudden Death (1995)", "Action"),
    (10, "GoldenEye (1995)", "Action|Adventure|Thriller"),
    (11, "American President, The (1995)", "Comedy|Drama|Romance"),
    (12, "Dracula: Dead and Loving It (1995)", "Comedy|Horror"),
]
USER_IDS = [1, 2, 3]
EMBEDDING_DIM = 4


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _build_artifacts(root: Path) -> tuple[Path, str]:
    """Write a complete approved-model artifact directory. Returns (dir, model sha256)."""
    from lumina_rec.models import MatrixFactorizationModel
    from lumina_rec.validation.artifact_manifest import write_artifact_manifest

    artifact_dir = root / "artifacts" / ARTIFACT_PATH
    artifact_dir.mkdir(parents=True)

    movie_ids = [movie_id for movie_id, _, _ in MOVIES]

    torch.manual_seed(0)
    model = MatrixFactorizationModel(
        num_users=len(USER_IDS),
        num_movies=len(movie_ids),
        embedding_dim=EMBEDDING_DIM,
    )
    model_path = artifact_dir / "recommender_model.pt"
    torch.save(
        {
            "state_dict": model.state_dict(),
            "num_users": len(USER_IDS),
            "num_movies": len(movie_ids),
            "embedding_dim": EMBEDDING_DIM,
            "model_name": MODEL_NAME,
            "model_version": MODEL_VERSION,
        },
        model_path,
    )

    mappings = {
        "user_to_idx": {str(user_id): idx for idx, user_id in enumerate(USER_IDS)},
        "movie_to_idx": {str(movie_id): idx for idx, movie_id in enumerate(movie_ids)},
        "idx_to_movie": {str(idx): movie_id for idx, movie_id in enumerate(movie_ids)},
    }
    (artifact_dir / "movielens_mappings.json").write_text(json.dumps(mappings), encoding="utf-8")

    csv_lines = ["movieId,title,genres"]
    csv_lines += [f'{movie_id},"{title}",{genres}' for movie_id, title, genres in MOVIES]
    (artifact_dir / "movies_metadata.csv").write_text("\n".join(csv_lines) + "\n", encoding="utf-8")

    metadata = {
        "model_name": MODEL_NAME,
        "model_version": MODEL_VERSION,
        "model_type": "matrix_factorization",
        "run_id": RUN_ID,
    }
    (artifact_dir / "model_metadata.json").write_text(json.dumps(metadata), encoding="utf-8")

    write_artifact_manifest(
        artifact_dir=artifact_dir,
        run_id=RUN_ID,
        model_name=MODEL_NAME,
        model_version=MODEL_VERSION,
    )

    return artifact_dir, _sha256(model_path)


def _enable_hermetic_mode() -> None:
    root = Path(tempfile.mkdtemp(prefix="lumina-hermetic-"))
    atexit.register(shutil.rmtree, root, ignore_errors=True)

    artifact_dir, model_sha256 = _build_artifacts(root)

    # Expected values for test_api.py (it falls back to backend/configs/approved_model.json).
    expected_path = root / "expected_model.json"
    expected_path.write_text(
        json.dumps(
            {
                "model_name": MODEL_NAME,
                "model_version": MODEL_VERSION,
                "model_run_id": RUN_ID,
                "model_sha256": model_sha256,
                "model_artifact_path": ARTIFACT_PATH,
            }
        ),
        encoding="utf-8",
    )

    # Forced, not setdefault: a developer's .env must not leak into a hermetic run.
    os.environ.update(
        {
            "LUMINA_EXPECTED_MODEL_CONFIG": str(expected_path),
            "MODEL_RUN_ID": RUN_ID,
            "MODEL_SHA256": model_sha256,
            "MODEL_ARTIFACT_PATH": ARTIFACT_PATH,
            "USE_MODEL_REGISTRY": "false",
            "APPROVED_MODEL_DIR": str(root / "approved"),
            "LUMINA_API_KEY": "local-dev-api-key",
            "LUMINA_RATE_LIMIT": "300/minute",
        }
    )

    import mlflow.artifacts

    def _local_download_artifacts(run_id=None, artifact_path=None, dst_path=None, **_kwargs):
        if run_id != RUN_ID or artifact_path != ARTIFACT_PATH:
            raise FileNotFoundError(f"No hermetic artifacts for run_id={run_id!r}, path={artifact_path!r}")
        return str(artifact_dir)

    mlflow.artifacts.download_artifacts = _local_download_artifacts


if os.getenv(HERMETIC_FLAG, "").lower() == "true":
    _enable_hermetic_mode()
