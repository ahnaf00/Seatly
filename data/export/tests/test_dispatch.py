import json

import pytest

import dispatch


def state(directory):
    return json.loads((directory / "journal.json").read_bytes())["state"]


@pytest.mark.parametrize("transition", ["uploaded_verified", "run_owed",
                                        "watermark_committed", "run_started"])
@pytest.mark.parametrize("timing", ["before", "after"])
def test_crash_and_resume(tmp_path, monkeypatch, transition, timing):
    manifest = {"batch_id": "example-batch", "row_count": 1}
    (tmp_path / "batch.manifest.json").write_text(json.dumps(manifest))
    dispatch.write_state(tmp_path, "extracted")
    effects = []

    def callback(name, required_state):
        def perform(batch, *args):
            assert batch == manifest
            assert state(tmp_path) == required_state
            # The host adapters use the batch ID as their idempotency key.
            effect = (name, batch["batch_id"])
            if effect not in effects:
                effects.append(effect)
        return perform

    callbacks = (callback("upload", "extracted"), callback("commit", "run_owed"),
                 callback("start", "watermark_committed"))
    write = dispatch.write_state

    def interrupt(directory, next_state):
        if (next_state, timing) == (transition, "before"):
            raise OSError("interrupted")
        write(directory, next_state)
        if (next_state, timing) == (transition, "after"):
            raise OSError("interrupted")

    with monkeypatch.context() as patch:
        patch.setattr(dispatch, "write_state", interrupt)
        with pytest.raises(OSError, match="interrupted"):
            dispatch.dispatch(tmp_path, *callbacks)
    assert dispatch.dispatch(tmp_path, *callbacks) == "run_started"
    assert dispatch.dispatch(tmp_path, *callbacks) == "run_started"
    assert effects == [(name, manifest["batch_id"]) for name in ("upload", "commit", "start")]


def test_empty_has_no_side_effects(tmp_path):
    (tmp_path / "batch.manifest.json").write_text('{"row_count": 0}')
    dispatch.write_state(tmp_path, "extracted")
    for _ in range(2):
        assert dispatch.dispatch(tmp_path, pytest.fail, pytest.fail, pytest.fail) == "empty"
        assert state(tmp_path) == "empty"


def test_failed_replace_preserves_complete_journal(tmp_path, monkeypatch):
    dispatch.write_state(tmp_path, "extracted")

    def fail(temporary, destination):
        assert state(tmp_path) == "extracted"
        assert json.loads(temporary.read_bytes()) == {"state": "uploaded_verified"}
        raise OSError("replace failed")

    monkeypatch.setattr(dispatch.os, "replace", fail)
    with pytest.raises(OSError, match="replace failed"):
        dispatch.write_state(tmp_path, "uploaded_verified")
    assert state(tmp_path) == "extracted"
    assert list(tmp_path.iterdir()) == [tmp_path / "journal.json"]
