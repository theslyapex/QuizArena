-- Internal tables are accessed only through narrowly scoped SECURITY DEFINER
-- routines in the private schema. No client-facing table policies are intended.
-- Enabling RLS adds defense in depth without granting direct table access.
ALTER TABLE private.question_admins ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.quick_matchmaking_queue ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.question_revision_history ENABLE ROW LEVEL SECURITY;

COMMENT ON TABLE private.question_admins IS
  'Internal question-administrator registry. Access is mediated by private.is_question_admin(); direct client table access is not granted.';
COMMENT ON TABLE private.quick_matchmaking_queue IS
  'Internal matchmaking queue. Access is mediated by authenticated SECURITY DEFINER matchmaking RPCs; direct client table access is not granted.';
COMMENT ON TABLE private.question_revision_history IS
  'Internal immutable question revision audit history. Access is mediated by privileged server-side routines; direct client table access is not granted.';
