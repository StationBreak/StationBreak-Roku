Edit ONLY src/components/LiveScene.bs. Two small changes. Change nothing else.

1. In `sub newAttempt()`, inside `if m.task <> invalid`, the comment above `m.task.snapshot = {}` overclaims. Replace that one comment line with:

        ' Best effort: the old run still holds its own copies until it ends; this only drops what the old node exposes.

   and add one line after `m.task.cache = {}`:

        m.task.result = {}

2. In `sub onSessionChanged()`, this line:

        else if ResultGateFingerprint(m.global.session) <> m.attemptFingerprint

   must also treat an empty current fingerprint as a different sign-in. Replace it with:

        else if not ResultGateSameSignIn({ fingerprint: ResultGateFingerprint(m.global.session), attemptFingerprint: m.attemptFingerprint })

   `ResultGateSameSignIn(view)` already exists in src/source/app/ResultGate.bs; it returns false when either fingerprint is "" or they differ. Do not edit ResultGate.bs.

Keep 4-space indentation and the file's existing style. BrightScript: no `then` keyword on `if` lines.
