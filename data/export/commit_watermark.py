from batch import JOB, connect, point_from_json, watermark


def commit_watermark(manifest):
    lower = point_from_json(manifest["window_from"]) if manifest["window_from"] is not None else None
    upper = point_from_json(manifest["window_to"])
    if lower is not None and upper <= lower:
        raise ValueError("Batch watermark does not advance")
    with connect() as conn:
        if lower is None:
            result = conn.execute(
                """
                INSERT INTO export_watermarks
                    (job, last_updated_at, last_booking_id, committed_at, created_at, updated_at)
                VALUES (%s, %s, %s, now(), now(), now())
                ON CONFLICT (job) DO NOTHING
                """,
                (JOB, *upper),
            )
        else:
            result = conn.execute(
                """
                UPDATE export_watermarks
                SET last_updated_at = %s, last_booking_id = %s, committed_at = now(), updated_at = now()
                WHERE job = %s AND (last_updated_at, last_booking_id) = (%s, %s)
                """,
                (*upper, JOB, *lower),
            )
        if result.rowcount == 1:
            return
        current = watermark(conn)
        if current is None or current < upper:
            raise RuntimeError("The batch starts at a stale watermark. Re-extract from the committed position.")
