import time


def test_valid_invoice_is_processed(platform, invoice):
    assert platform.process(invoice)
    assert platform.invoice()["status"] == "PROCESSED"


def test_duplicate_message_is_processed_once(platform, invoice):
    assert platform.process(invoice, "msg-1")
    assert platform.process(invoice, "msg-2")
    assert platform.invoice()["attempts"] == 1


def test_same_invoice_with_different_amount_is_rejected(platform, invoice):
    platform.process(invoice)
    assert not platform.process({**invoice, "amount": 999})
    assert platform.invoice()["status"] == "PROCESSED"


def test_invalid_invoice_is_not_stored(platform, invoice):
    assert not platform.process({**invoice, "amount": 0})
    assert platform.invoice() is None


def test_active_lock_blocks_second_worker(platform, invoice):
    parsed = platform.processor.validate_invoice(invoice)
    assert platform.processor.acquire_lock(parsed, "worker-1") == "ACQUIRED"
    assert not platform.process(invoice)


def test_expired_lock_is_recovered(platform, invoice, monkeypatch):
    parsed = platform.processor.validate_invoice(invoice)
    platform.processor.acquire_lock(parsed, "crashed-worker")

    later = time.time() + 120
    monkeypatch.setattr(time, "time", lambda: later)

    assert platform.process(invoice)
    assert platform.invoice()["status"] == "PROCESSED"


def test_failure_simulation_is_off_by_default(platform, invoice):
    assert platform.process({**invoice, "invoice_id": "INV-10004"})


def test_simulated_temporary_failure_recovers(platform, invoice, monkeypatch):
    monkeypatch.setattr(platform.processor, "SIMULATE_FAILURES", True)
    message = {**invoice, "invoice_id": "INV-10003"}

    assert not platform.process(message)
    assert platform.invoice("INV-10003")["status"] == "RETRYABLE"

    assert platform.process(message)
    assert platform.invoice("INV-10003")["status"] == "PROCESSED"
