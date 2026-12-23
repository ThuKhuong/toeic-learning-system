-- Migration: Introduce test_questions junction table (N-N between tests and questions)
-- Moves test_id and order_in_test out of questions into test_questions so a single
-- question can belong to multiple tests with independent ordering.

BEGIN;

CREATE TABLE IF NOT EXISTS test_questions (
    test_id INTEGER NOT NULL REFERENCES tests(test_id) ON DELETE CASCADE,
    question_id INTEGER NOT NULL REFERENCES questions(question_id) ON DELETE CASCADE,
    order_in_test INTEGER NOT NULL CHECK (order_in_test > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (test_id, question_id),
    UNIQUE (test_id, order_in_test)
);

CREATE INDEX IF NOT EXISTS idx_test_questions_question ON test_questions (question_id);
CREATE INDEX IF NOT EXISTS idx_test_questions_test_order ON test_questions (test_id, order_in_test);

DO $$
DECLARE
    has_test_id BOOLEAN;
    has_order BOOLEAN;
    expected_count INTEGER;
    migrated_count INTEGER;
BEGIN
    SELECT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = current_schema()
          AND table_name = 'questions'
          AND column_name = 'test_id'
    ) INTO has_test_id;

    SELECT EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = current_schema()
          AND table_name = 'questions'
          AND column_name = 'order_in_test'
    ) INTO has_order;

    IF has_test_id THEN
        SELECT COUNT(*) INTO expected_count FROM questions WHERE test_id IS NOT NULL;

        IF has_order THEN
            INSERT INTO test_questions (test_id, question_id, order_in_test, created_at)
            SELECT
                q.test_id,
                q.question_id,
                COALESCE(
                    NULLIF(q.order_in_test, 0),
                    ROW_NUMBER() OVER (PARTITION BY q.test_id ORDER BY q.order_in_test NULLS LAST, q.question_id)
                )::INTEGER,
                COALESCE(q.created_at, CURRENT_TIMESTAMP)
            FROM questions q
            WHERE q.test_id IS NOT NULL
            ON CONFLICT (test_id, question_id) DO NOTHING;

            -- Preserve order_in_test into source_question_number when safe (no duplicate in same source_set/part)
            IF EXISTS (
                SELECT 1 FROM information_schema.columns
                WHERE table_schema = current_schema()
                  AND table_name = 'questions'
                  AND column_name = 'source_question_number'
            ) THEN
                UPDATE questions q
                SET source_question_number = q.order_in_test
                WHERE q.source_question_number IS NULL
                  AND q.order_in_test IS NOT NULL
                  AND (
                      q.source_set IS NULL
                      OR NOT EXISTS (
                          SELECT 1 FROM questions other
                          WHERE other.question_id <> q.question_id
                            AND other.source_set IS NOT NULL
                            AND lower(other.source_set) = lower(q.source_set)
                            AND other.part_number = q.part_number
                            AND other.source_question_number = q.order_in_test
                      )
                  );
            END IF;
        ELSE
            INSERT INTO test_questions (test_id, question_id, order_in_test, created_at)
            SELECT
                q.test_id,
                q.question_id,
                ROW_NUMBER() OVER (PARTITION BY q.test_id ORDER BY q.question_id)::INTEGER,
                COALESCE(q.created_at, CURRENT_TIMESTAMP)
            FROM questions q
            WHERE q.test_id IS NOT NULL
            ON CONFLICT (test_id, question_id) DO NOTHING;
        END IF;

        SELECT COUNT(*) INTO migrated_count
        FROM test_questions tq
        JOIN questions q ON q.question_id = tq.question_id AND q.test_id = tq.test_id;

        IF migrated_count < expected_count THEN
            RAISE EXCEPTION 'Migration count mismatch: expected %, migrated %', expected_count, migrated_count;
        END IF;
    END IF;

    IF has_test_id OR has_order THEN
        ALTER TABLE questions DROP CONSTRAINT IF EXISTS uq_test_question_order;
        ALTER TABLE questions DROP CONSTRAINT IF EXISTS questions_order_in_test_check;
        ALTER TABLE questions DROP CONSTRAINT IF EXISTS questions_test_id_fkey;
        DROP INDEX IF EXISTS idx_questions_test;
        ALTER TABLE questions DROP COLUMN IF EXISTS test_id;
        ALTER TABLE questions DROP COLUMN IF EXISTS order_in_test;
    END IF;
END $$;

COMMIT;
