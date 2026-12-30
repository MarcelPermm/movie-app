from pathlib import Path
import sys

import pytest
from fastapi import FastAPI, HTTPException
from fastapi.testclient import TestClient

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import budget_cloud as cloud


def test_nested_organizer_does_not_require_migrating_older_profiles():
    cloud.validate_progress({"organizer": {"pins": ["Кино", "Языки"]}})
    cloud.validate_progress({"organizer": {
        "diaryV6": {"id": {"levels": {"2": 7}, "txt": "example"}},
        "atlasV6": {"en": {"records": {"t1": {"stage": 1}}},
                    "es": {"sets": {"a": {"name": "Viaje", "ids": {"x": True}}}}},
    }})


@pytest.mark.parametrize("field", [
    {"diaryV6": []}, {"diaryV6": {"id": None}}, {"atlasV6": {"en": []}},
    {"atlasV6": {"es": {"records": ["bad"]}}}, {"atlasV6": {"es": {"books": {"0": 4}}}},
])
def test_invalid_container_is_rejected_before_storing(field):
    with pytest.raises(HTTPException) as e:
        cloud.validate_progress({"organizer": field})
    assert e.value.status_code == 422


def test_revalidate_flutter_files_but_keep_other_cache_rules():
    api = FastAPI()
    api.middleware("http")(cloud.observe_changes)

    @api.get("/{file:path}")
    def resource(file: str):
        return {"file": file}

    client = TestClient(api)
    for path in ["/monkey/", "/monkey/flutter_bootstrap.js", "/monkey/main.dart.js",
                 "/monkey/assets/AssetManifest.bin.json", "/monkey/version.json",
                 "/monkey/flutter.js", "/monkey/assets/assets/atlas/day_air.webp"]:
        assert client.get(path).headers["Cache-Control"] == "no-cache"
    assert "Cache-Control" not in client.get("/monkey/assets/font.ttf").headers
