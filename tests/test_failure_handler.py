import time


def archived(platform):
    return platform.failures.scan()["Items"]


def lock_and_crash(platform, invoice):
    """Leave the invoice as a worker that timed out would leave it."""
    parsed = platform.processor.validate_invoice(invoice)
    platform.processor.acquire_lock(parsed, "timed-out-worker")


def test_failed_invoice_is_archived_and_marked(
    platform, invoice, monkeypatch
):
    monkeypatch.setattr(platform.processor, "SIMULATE_FAILURES", True)
    message = {**invoice, "invoice_id": "INV-10004"}
    assert not platform.process(message)

    assert platform.handle_dlq(message)

    assert platform.invoice("INV-10004")["status"] == "FAILED"
    assert archived(platform)[0]["state_update_result"] == "STATE_UPDATED"


def test_malformed_message_is_archived(platform):
    assert platform.handle_dlq("not-json")
    assert archived(platform)[0]["failure_type"] == "MALFORMED_JSON"


def test_processed_invoice_is_not_marked_failed(platform, invoice):
    platform.process(invoice)
    assert platform.handle_dlq(invoice)
    assert platform.invoice()["status"] == "PROCESSED"


def test_timed_out_invoice_is_marked_failed(platform, invoice, monkeypatch):
    lock_and_crash(platform, invoice)

    later = time.time() + 120
    monkeypatch.setattr(time, "time", lambda: later)

    assert platform.handle_dlq(invoice)

    item = platform.invoice()
    assert item["status"] == "FAILED"
    assert "timed out" in item["error_message"]
    assert "processing_token" not in item


def test_active_worker_is_not_interrupted(platform, invoice, monkeypatch):
    lock_and_crash(platform, invoice)

    # Lease still active: the DLQ message must be retried later
    assert not platform.handle_dlq(invoice)
    assert platform.invoice()["status"] == "PROCESSING"

    later = time.time() + 120
    monkeypatch.setattr(time, "time", lambda: later)

    assert platform.handle_dlq(invoice)
    assert platform.invoice()["status"] == "FAILED"
    assert len(archived(platform)) == 1
