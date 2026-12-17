# 0.005_48 import and activity candidate

Based on 210a393 (_47); earlier downloads remain immutable.

- Import a standalone script as first action; confirm external entry import
  into an existing empty or populated project; verify cancel, folder layout,
  collision refusal and failed-save rollback. Original source stays unchanged.
- Test first creation and recreation after deletion of Makefile, .iss and .wxp
  without save dialogs; existing differing recipes still require review.
- Verify green steady idle and blinking busy, amber waiting/stopping, red failed.
  Confirm the cluster remains visible on all tabs, and on compact/DPI windows.
- Run source and built-distribution regressions, native Windows qualification
  and original application harness. Do not infer full runtime qualification
  from model tests.
- Prior PE icon and installed Wx::Demo runtime verification remain outstanding.
  No official release, master merge or CPAN upload.
