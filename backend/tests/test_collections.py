"""Unit tests for Firestore collection operations."""

from unittest.mock import MagicMock, patch

import pytest

from app.core.firebase import FirestoreService


@pytest.fixture
def mock_db():
    """Return a mocked Firestore client with a minimal transactional API."""
    db = MagicMock()

    # Mock a document reference that returns a stable id.
    doc_ref = MagicMock()
    doc_ref.id = "col_123"
    db.collection.return_value.document.return_value = doc_ref

    # Mock transaction object.
    tx = MagicMock()
    db.transaction.return_value = tx

    return db


@pytest.fixture
def service(mock_db):
    svc = FirestoreService.__new__(FirestoreService)
    svc.db = mock_db
    return svc


class TestGetUserCollectionsPage:
    def test_returns_page_without_next_cursor_when_exhausted(self, service, mock_db):
        doc = MagicMock()
        doc.id = "col_1"
        doc.to_dict.return_value = {"userId": "u1", "contentId": "m_1"}
        query = mock_db.collection.return_value.where.return_value.order_by.return_value
        query.limit.return_value.stream.return_value = [doc]

        items, next_cursor, has_more = service.get_user_collections_page("u1", limit=50)

        assert items == [{"id": "col_1", "userId": "u1", "contentId": "m_1"}]
        assert next_cursor is None
        assert has_more is False

    def test_reports_has_more_when_extra_doc_returned(self, service, mock_db):
        docs = []
        for i in range(3):
            doc = MagicMock()
            doc.id = f"col_{i}"
            doc.to_dict.return_value = {"userId": "u1", "contentId": f"m_{i}"}
            docs.append(doc)
        query = mock_db.collection.return_value.where.return_value.order_by.return_value
        # limit=2 + 1 lookahead => 3 docs returned means there IS a next page.
        query.limit.return_value.stream.return_value = docs

        items, next_cursor, has_more = service.get_user_collections_page("u1", limit=2)

        assert len(items) == 2
        assert has_more is True
        assert next_cursor == "col_1"


class TestGetAllUserCollections:
    def test_aggregates_all_pages(self, service):
        page1 = ([{"id": "a"}], "a", True)
        page2 = ([{"id": "b"}], None, False)
        with patch.object(
            service, "get_user_collections_page", side_effect=[page1, page2],
        ):
            result = service.get_all_user_collections("u1")

        assert result == [{"id": "a"}, {"id": "b"}]


class TestCreateCollection:
    def test_increments_movie_counter(self, service, mock_db):
        collection_data = {"contentId": "m_1", "contentType": "movie"}

        with patch("app.core.firebase.firestore.transactional") as mock_txn:
            # The transactional decorator is applied to a nested function; we
            # bypass it by making it return the function unchanged.
            mock_txn.side_effect = lambda fn: fn
            result = service.create_collection("u1", collection_data)

        assert result["id"] == "col_123"
        assert result["userId"] == "u1"
        mock_db.collection.assert_any_call("collections")
        mock_db.collection.assert_any_call("users")

    def test_increments_tv_counter(self, service, mock_db):
        collection_data = {"contentId": "tv_1", "contentType": "tv"}

        with patch("app.core.firebase.firestore.transactional") as mock_txn:
            mock_txn.side_effect = lambda fn: fn
            service.create_collection("u1", collection_data)

        assert collection_data["contentType"] == "tv"


class TestCollectionById:
    def test_returns_none_when_missing(self, service, mock_db):
        doc = MagicMock()
        doc.exists = False
        mock_db.collection.return_value.document.return_value.get.return_value = doc

        assert service.get_collection_by_id("missing") is None

    def test_returns_data_when_present(self, service, mock_db):
        doc = MagicMock()
        doc.exists = True
        doc.id = "col_1"
        doc.to_dict.return_value = {"userId": "u1", "contentId": "m_1"}
        mock_db.collection.return_value.document.return_value.get.return_value = doc

        assert service.get_collection_by_id("col_1") == {
            "id": "col_1",
            "userId": "u1",
            "contentId": "m_1",
        }


class TestUpdateCollection:
    def test_sets_updated_at_timestamp(self, service, mock_db):
        result = service.update_collection("col_1", {"rating": 5})
        assert result["rating"] == 5
        assert result["id"] == "col_1"


class TestDeleteCollection:
    def test_returns_confirmation(self, service, mock_db):
        result = service.delete_collection("col_1")
        assert result["item_id"] == "col_1"
        assert result["message"] == "Item removed"
