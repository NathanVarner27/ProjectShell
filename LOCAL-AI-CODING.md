# ProjectShell local AI development (supervised workflows)

ProjectShell can connect a project to an existing local OpenCode/Ollama setup.
It checks available RAM, GPU resources, managed storage and exact installed
models, then provides benchmark-based guidance. It does not guarantee that a
computer can run a capable coding model. Use AI Development Engines > OpenCode
> AI Benchmark and Setup to discover and connect existing tools, review missing
dependencies, and benchmark an installed model. Downloads and installation are
operator-approved and license-dependent.

## Launch-time checks
Before inference, ProjectShell checks the selected native handler and its exact
loopback listener, offers the reviewed local-only startup if stopped, and checks
installed models. It never starts a duplicate engine, automatically installs
or pulls a model, or retries inference. Missing required files can be linked
or acquired through the existing approval-based setup routes. Optional Git,
GitHub CLI, Python, Node.js/npm and PowerShell 7 are reported without blocking
a route that does not need them. Detected files are not proof of compatibility.
Native controls also require Node.js/npm and the reviewed OpenCode 1.19.6 TUI dependency receipt;
if missing, use portable/Prepare-ProjectShell-Tui-Dependencies.ps1 with
PowerShell 7 and Node.js/npm. Interface-only review never requires Ollama;
direct Ollama coding does not require OpenCode or the UI dependency tree.
Native handoff offers an explicit selection from installed exact-digest models
that meet the current 4096-context RAM and storage checks. A 3/3 direct coding
microbenchmark is labelled separately from context-only diagnostics; 7B still
requires its current exact benchmark evidence. No automatic model switch, and
no model gains file-edit or execution tools.
Session 20 can generate one structured exact-replacement proposal from a
selected source excerpt using a local model, then transfer the validated JSON
straight to the existing OLD/NEW review without a clipboard. Missing, duplicate
or outside-excerpt anchors and incomplete output are refused. The explicit
private-copy, reviewed test-command and original-file promotion approvals remain.

Guided Ollama startup uses a hidden launcher with separate stdout.log and
stderr.log in the displayed handler session folder. If Ollama exits while
OpenCode is running, interrupt the retry, return to ProjectShell, and review
the handler logs; do not start a duplicate server or assume a model response
completed. A recovered handler still needs fresh launch-time checks.

## Moving a project from another AI assistant

1. Keep the project source on the computer. Make a short handoff Markdown file
   with goals, current status, key files, design decisions, tests and the next
   task. Do not include passwords, tokens or personal data.
2. Register the project's actual development folder. The Development Workspace
   Builder can inventory scattered source, identify collisions, assemble a
   private review copy and verify selected build/test commands.
3. Open the project session. Option 18 reviews selected handoff/source excerpts,
   optional linked component documentation and memory. Option 23 performs one
   controlled direct local coding request on reviewed context. Direct coding
   currently requires a current passing benchmark for the exact supported 7B
   model and sufficient available resources.
4. Review the answer manually. Option 20 stages exact old/new text replacements
   in a private copy, with optional explicitly approved local build/test commands.
   Option 21 promotes one tested source file with explicit approval and local
   rollback evidence. No automatic Git commit, publication or arbitrary model
   tool calls occur in this route.
5. Option 19 links a component reference without executing its source. Option 22
   manages manually saved local notes. Global is the default, with scoped,
   private and Off modes and app/group sharing controls. Existing chat history
   is not imported, and already submitted text cannot be recalled.
6. Option 24 optionally links existing NDLog for fixed outcome metadata. Off is
   the default; Basic records fixed events, Verbose adds approved numeric counts.
   No prompts, answers, source text or memory notes enter the tracking bridge.

Native OpenCode controls include Return to ProjectShell, Attach files, Memory,
Other projects and working/ready status. They currently use the exact reviewed
OpenCode 1.19.6 and pinned UI dependencies. Interface-only mode deliberately
has no inference; use the reviewed local coding route for actual model requests.

## Storage and portable setup

Ordinary installed applications may be on C:. Managed development/AI data
requires a configured healthy non-C local destination and no automatic fallback.
A machine without that storage option must defer the managed workflow. Storage,
RAM, model identity and handler checks are not bypassed. If the local server
disconnects, no completed benchmark is claimed; restart only after inspection.

The separately reviewed portable setup creates a fresh project instance with
private App, Data and Links folders. It does not copy another user's memory,
credentials, receipts or absolute project paths. The project and tools directory
are chosen locally; existing tools may be linked. Do not move a configured
instance to an alternate drive without reviewing paths and shortcuts.

A portable installation is not autonomous coding, a replacement for tests or a
promise of continuous server availability. Cross-project access depends on
local review and explicit selected context. Existing software and licenses
remain separate; no bundled model, Node dependency tree or NDLog installation.
