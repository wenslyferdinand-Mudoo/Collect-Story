"""Contention is explicit, bounded and uses a fresh transaction."""
from unittest.mock import Mock
import pytest
from fastapi import HTTPException
from google.api_core.exceptions import Aborted
from app.core import firestore_transactions as retry


def test_aborted_read_retries_with_fresh_transaction(monkeypatch):
    monkeypatch.setattr(retry.time, "sleep", lambda _: None)
    client = Mock()
    transactions = [object(), object()]
    client.transaction.side_effect = transactions
    apply = Mock(side_effect=[Aborted("synthetic lock timeout"), "committed"])
    assert retry.run_transaction(client, apply) == "committed"
    assert [call.args[0] for call in apply.call_args_list] == transactions


def test_contention_exhaustion_reports_retryable_503(monkeypatch):
    monkeypatch.setattr(retry.time, "sleep", lambda _: None)
    client = Mock()
    apply = Mock(side_effect=Aborted("synthetic"))
    with pytest.raises(HTTPException) as error:
        retry.run_transaction(client, apply)
    assert error.value.status_code == 503
    assert apply.call_count == 4


def test_domain_validation_is_never_retried():
    client = Mock()
    apply = Mock(side_effect=ValueError("bad synthetic input"))
    with pytest.raises(ValueError):
        retry.run_transaction(client, apply)
    assert apply.call_count == 1
