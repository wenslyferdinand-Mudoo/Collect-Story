"""Opt-in idempotency tests against a synthetic, loopback-only Firestore."""
import os
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

import pytest

from test_viewing_history_owner_contract import firebase, viewing_history
from test_viewing_history_owner_emulator import _request

pytestmark = pytest.mark.skipif(
    os.getenv("RUN_HISTORY_OWNER_EMULATOR") != "1",
    reason="requires isolated loopback Firestore emulator",
)


@pytest.fixture
def qa(monkeypatch):
    from google.auth.credentials import AnonymousCredentials
    from google.cloud.firestore import Client

    host = os.environ.get("FIRESTORE_EMULATOR_HOST", "")
    assert host.startswith("127.0.0.1:") and host.rsplit(":", 1)[1].isdigit()
    client = Client(project="demo-collect-story-history",
                    credentials=AnonymousCredentials(), database="default")
    assert client.project == "demo-collect-story-history"
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: client)
    service = firebase.FirestoreService()
    monkeypatch.setattr(viewing_history, "get_db_service", lambda: service)
    uid = "synthetic-history-" + uuid4().hex
    other = "synthetic-history-" + uuid4().hex
    for owner in (uid, other):
        client.collection("users").document(owner).set({"id": owner})
    try:
        yield client, uid, other
    finally:
        for owner in (uid, other):
            for doc in client.collection("viewingHistory").where("userId", "==", owner).stream():
                doc.reference.delete()
            client.recursive_delete(client.collection("users").document(owner))
        client.close()


def _payload(request_id, content_id="42"):
    return {
        "clientRequestId": request_id,
        "contentId": content_id,
        "contentType": "movie",
        "title": "Synthetic",
        "personalNote": "synthetic private note",
    }


def test_duplicate_requests_and_concurrency_create_only_one_entry(qa):
    client, uid, _ = qa
    key = str(uuid4())
    with ThreadPoolExecutor(max_workers=3) as pool:
        responses = list(pool.map(
            lambda _: _request(uid, "POST", "/", _payload(key)), range(3),
        ))
    assert all(r.status_code == 200 for r in responses), [r.text for r in responses]
    assert len({r.json()["id"] for r in responses}) == 1
    rows = list(client.collection("viewingHistory").where("userId", "==", uid).stream())
    assert len(rows) == 1


def test_key_scoped_to_owner_conflicts_on_different_title_and_cannot_resurrect(qa):
    client, uid, other = qa
    key = str(uuid4())
    first = _request(uid, "POST", "/", _payload(key))
    assert first.status_code == 200
    first_id = first.json()["id"]
    another = _request(other, "POST", "/", _payload(key))
    assert another.status_code == 200
    assert another.json()["id"] != first_id
    assert _request(uid, "POST", "/", _payload(key, "99")).status_code == 409
    assert _request(uid, "DELETE", f"/{first_id}").status_code == 200
    assert _request(uid, "POST", "/", _payload(key)).status_code == 409
    assert not client.collection("viewingHistory").document(first_id).get().exists
    assert list(client.collection("viewingHistory").where("userId", "==", uid).stream()) == []


def test_legacy_clients_keep_distinct_viewings_and_malformed_keys_rejected(qa):
    client, uid, _ = qa
    body = _payload("invalid")
    assert _request(uid, "POST", "/", body).status_code == 422
    body.pop("clientRequestId")
    first = _request(uid, "POST", "/", body)
    second = _request(uid, "POST", "/", body)
    assert first.status_code == second.status_code == 200
    assert first.json()["id"] != second.json()["id"]
    assert len(list(client.collection("viewingHistory").where("userId", "==", uid).stream())) == 2
