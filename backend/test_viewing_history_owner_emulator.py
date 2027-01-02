"""Opt-in viewing history authorization test, loopback demo only."""
import os
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

import pytest
from fastapi import FastAPI
from fastapi.testclient import TestClient

from test_viewing_history_owner_contract import firebase, viewing_history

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
    client = Client(
        project="demo-collect-story-history",
        credentials=AnonymousCredentials(),
        database="default",
    )
    assert client.project == "demo-collect-story-history"
    monkeypatch.setattr(firebase, "get_firestore_client", lambda: client)
    service = firebase.FirestoreService()
    monkeypatch.setattr(viewing_history, "get_db_service", lambda: service)
    uid = "synthetic-history-" + uuid4().hex
    other = "synthetic-other-" + uuid4().hex
    first = service.create_viewing_history(uid, {
        "contentId": "42", "contentType": "movie", "title": "Synthetic",
        "personalNote": "original", "viewingDate": "unknown",
    })
    second = service.create_viewing_history(other, {
        "contentId": "42", "contentType": "movie", "title": "Synthetic",
        "personalNote": "other-private",
    })
    try:
        yield client, uid, other, first["id"], second["id"]
    finally:
        # Only IDs created by this isolated synthetic fixture.
        for doc_id in (first["id"], second["id"]):
            client.collection("viewingHistory").document(doc_id).delete()
        client.close()


def _request(uid, method, path, body=None):
    app = FastAPI()
    app.include_router(viewing_history.router)
    app.dependency_overrides[viewing_history.get_current_user] = lambda: {"id": uid}
    with TestClient(app) as http:
        return http.request(method, path, json=body)


def test_real_firestore_transaction_is_owner_bound_under_concurrent_mutations(qa):
    client, uid, other, first, second = qa
    with ThreadPoolExecutor(max_workers=3) as pool:
        jobs = [
            pool.submit(_request, uid, "PUT", f"/{first}", {"personalNote": "mine"}),
            pool.submit(_request, other, "PUT", f"/{first}", {"personalNote": "intrusion"}),
            pool.submit(_request, other, "DELETE", f"/{first}"),
        ]
        results = [j.result() for j in jobs]
    assert [r.status_code for r in results] == [200, 404, 404], [r.text for r in results]
    assert results[0].json()["userId"] == uid
    assert results[0].json()["id"] == first
    doc = client.collection("viewingHistory").document(first)
    assert doc.get().to_dict()["personalNote"] == "mine"
    assert _request(uid, "DELETE", f"/{second}").status_code == 404
    response = _request(uid, "DELETE", f"/{first}")
    assert response.status_code == 200
    assert response.json() == {"message": "Entry deleted", "entry_id": first}
    assert not doc.get().exists
    assert client.collection("viewingHistory").document(second).get().to_dict()["personalNote"] == "other-private"
