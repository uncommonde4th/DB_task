CREATE TABLE IF NOT EXISTS public.audit_log (
    audit_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    entity_table VARCHAR(63) NOT NULL,
    entity_id BIGINT NOT NULL,
    operation VARCHAR(10) NOT NULL,
    changed_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
    changed_by TEXT NOT NULL DEFAULT session_user,
    transaction_id BIGINT NOT NULL DEFAULT txid_current(),
    old_data JSONB,
    new_data JSONB,
    CONSTRAINT audit_log_operation_valid
        CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE'))
);

CREATE INDEX IF NOT EXISTS audit_log_entity_history_idx
    ON public.audit_log (entity_table, entity_id, changed_at DESC);

CREATE INDEX IF NOT EXISTS audit_log_changed_at_idx
    ON public.audit_log (changed_at DESC);

CREATE OR REPLACE FUNCTION public.skyroute_write_audit_log()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_old_data JSONB;
    v_new_data JSONB;
    v_row_data JSONB;
    v_entity_id BIGINT;
    v_pk_column TEXT;
BEGIN
    v_pk_column := TG_ARGV[0];

    IF v_pk_column IS NULL OR v_pk_column = '' THEN
        RAISE EXCEPTION 'Audit trigger requires a primary-key column argument';
    END IF;

    IF TG_OP = 'INSERT' THEN
        v_new_data := to_jsonb(NEW);
        v_row_data := v_new_data;
    ELSIF TG_OP = 'UPDATE' THEN
        v_old_data := to_jsonb(OLD);
        v_new_data := to_jsonb(NEW);
        v_row_data := v_new_data;
    ELSIF TG_OP = 'DELETE' THEN
        v_old_data := to_jsonb(OLD);
        v_row_data := v_old_data;
    ELSE
        RAISE EXCEPTION 'Unsupported audit operation: %', TG_OP;
    END IF;

    v_entity_id := (v_row_data ->> v_pk_column)::BIGINT;

    INSERT INTO public.audit_log (
        entity_table,
        entity_id,
        operation,
        changed_at,
        changed_by,
        transaction_id,
        old_data,
        new_data
    )
    VALUES (
        TG_TABLE_NAME,
        v_entity_id,
        TG_OP,
        clock_timestamp(),
        session_user,
        txid_current(),
        v_old_data,
        v_new_data
    );

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS bookings_audit_row_change ON public.bookings;
CREATE TRIGGER bookings_audit_row_change
AFTER INSERT OR UPDATE OR DELETE ON public.bookings
FOR EACH ROW
EXECUTE FUNCTION public.skyroute_write_audit_log('booking_id');

DROP TRIGGER IF EXISTS tickets_audit_row_change ON public.tickets;
CREATE TRIGGER tickets_audit_row_change
AFTER INSERT OR UPDATE OR DELETE ON public.tickets
FOR EACH ROW
EXECUTE FUNCTION public.skyroute_write_audit_log('ticket_id');

COMMENT ON TABLE public.audit_log IS
    'Append-only audit history for changes to bookings and tickets.';
COMMENT ON FUNCTION public.skyroute_write_audit_log() IS
    'Generic AFTER-row trigger function that stores old/new JSONB images for bookings and tickets.';

CREATE OR REPLACE FUNCTION public.skyroute_prevent_audit_log_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog
AS $$
BEGIN
    RAISE EXCEPTION 'Audit history is immutable; operation % is not permitted', TG_OP
        USING ERRCODE = '42501';
END;
$$;

DROP TRIGGER IF EXISTS audit_log_immutable ON public.audit_log;
CREATE TRIGGER audit_log_immutable
BEFORE UPDATE OR DELETE ON public.audit_log
FOR EACH ROW
EXECUTE FUNCTION public.skyroute_prevent_audit_log_mutation();

REVOKE UPDATE, DELETE, TRUNCATE ON public.audit_log FROM PUBLIC;

