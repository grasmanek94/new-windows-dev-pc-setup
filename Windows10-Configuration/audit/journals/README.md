# Clean PC deployment journals

These are sanitized exports from live Setup runs on the clean PC. Each entry identifies the setting, the change order, and the previous and requested states. It preserves portable scalar values and records when a value was omitted.

| Run | Journal entries |
| --- | ---: |
| [Original default run](clean-reference-default.json) | 279 |
| [Expanded default run](clean-reference-expanded.json) | 267 |
| [Final default run](clean-reference-final.json) | 47 |
| [First online default run](clean-reference-online.json) | 36 |
| [Online default retest](clean-reference-online-retest.json) | 9 |
| [Hyper-V management correction](clean-reference-online-hyperv-correction.json) | 1 |

The exports are audit evidence. Rollback uses the original journal on the test PC, including its machine and profile bindings. The original journals retain the exact values, device information, and target paths used for recovery. See the [baseline comparison](../../BASELINE-COMPARISON.md) for the corresponding Setup results and post-restart verification.
