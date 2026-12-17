import { util } from '@kit.ArkTS'
import { describe, expect, it } from '@ohos/hypium'
import { AttachmentType, MessageAttachment } from '../main/ets/models/ChatModels'
import { getDocumentAttachmentRegistryService } from '../main/ets/services/DocumentAttachmentRegistryService'
import {
  getSystemFontRegistryService,
  SandboxFontEntry,
  VIRTUAL_NATIVE_SYSTEM_FONTS_DIR,
  VIRTUAL_SYSTEM_FONTS_DIR
} from '../main/ets/services/SystemFontRegistryService'
import {
  getWorkspaceTerminalService,
  looksLikeRawPythonScript,
  parseVirtualShellScript,
  sanitizeAttachmentWorkspaceFileName,
  WorkspaceTerminalExecutionOptions
} from '../main/ets/services/WorkspaceTerminalService'
import { encodeUtf8Bytes } from '../main/ets/services/terminal/TerminalVirtualFs'
import {
  buildSplitDiffRows,
  computeUnifiedTextDiff,
  computeWorkspaceDiff,
  inferDiffLanguageBadge,
  parseDiffPreviewLines,
  parseStructuredGitDiff,
  summarizeWorkspaceChangesText,
  WorkspaceFileSnapshotItem
} from '../main/ets/utils/WorkspaceDiffUtils'
import { isBuiltinToolSourceLabel } from '../main/ets/utils/ToolDisplayTextUtils'
import { extractWorkspaceChangesFromToolResults } from '../main/ets/components/WorkspaceFileDiffCard'

function utf8Bytes(text: string): Uint8Array {
  return new util.TextEncoder().encodeInto(text)
}

export default function workspaceTerminalTest() {
  describe('workspaceTerminalTest', () => {
    it('parses_chained_commands_pipes_and_heredocs_in_both_redirection_orders', 0, () => {
      const script = [
        'mkdir -p salesetl tests && cat << \'EOF\' > salesetl/pipeline.py',
        'def clean(x):',
        '    return x.strip()',
        'EOF',
        'cat > tests/test_clean.py << "PY"',
        'from salesetl.pipeline import clean',
        'assert clean(" hi ") == "hi"',
        'PY',
        'ls -la | grep salesetl || echo fallback'
      ].join('\n')

      const nodes = parseVirtualShellScript(script)
      expect(nodes.length).assertEqual(5)
      expect(nodes[0].condition).assertEqual('')
      expect(nodes[1].condition).assertEqual('&&')
      expect(nodes[1].pipeline[0].redirections.length).assertEqual(2)
      expect(nodes[1].pipeline[0].redirections[0].kind).assertEqual('heredoc')
      expect(nodes[1].pipeline[0].redirections[0].heredocBody).assertEqual('def clean(x):\n    return x.strip()\n')
      expect(nodes[1].pipeline[0].redirections[1].kind).assertEqual('write')
      expect(nodes[2].pipeline[0].redirections[0].kind).assertEqual('write')
      expect(nodes[2].pipeline[0].redirections[1].kind).assertEqual('heredoc')
      expect(nodes[3].pipeline.length).assertEqual(2)
      expect(nodes[4].condition).assertEqual('||')
    })

    it('detects_accidental_raw_python_snippets_without_misclassifying_shell_commands', 0, () => {
      expect(looksLikeRawPythonScript('import pandas as pd\nprint(pd.__version__)')).assertTrue()
      expect(looksLikeRawPythonScript('from pathlib import Path\nx = 1')).assertTrue()
      expect(looksLikeRawPythonScript('ls -la && python3 main.py')).assertFalse()
      expect(looksLikeRawPythonScript('cat << \'EOF\' > app.py\nimport os\nEOF')).assertFalse()
    })

    it('computes_added_modified_deleted_and_binary_workspace_diffs_accurately', 0, () => {
      const before: WorkspaceFileSnapshotItem[] = [
        new WorkspaceFileSnapshotItem('src/app.py', utf8Bytes('line1\nline2\nline3\n'), 100),
        new WorkspaceFileSnapshotItem('old.txt', utf8Bytes('remove me\nsecond\n'), 100),
        new WorkspaceFileSnapshotItem('unchanged.md', utf8Bytes('# Title\n'), 100)
      ]
      const after: WorkspaceFileSnapshotItem[] = [
        new WorkspaceFileSnapshotItem('src/app.py', utf8Bytes('line1\nline2_updated\nline2_extra\nline3\n'), 200),
        new WorkspaceFileSnapshotItem('src/new_helper.py', utf8Bytes('def helper():\n    return 42\n'), 200),
        new WorkspaceFileSnapshotItem('unchanged.md', utf8Bytes('# Title\n'), 100),
        new WorkspaceFileSnapshotItem('assets/logo.png', new Uint8Array([0x89, 0x50, 0x4E, 0x47, 0x00, 0xFF]), 200)
      ]

      const diff = computeWorkspaceDiff(before, after)
      expect(diff.addedCount).assertEqual(2)
      expect(diff.modifiedCount).assertEqual(1)
      expect(diff.deletedCount).assertEqual(1)
      expect(diff.totalAddedLines).assertEqual(4)
      expect(diff.totalRemovedLines).assertEqual(3)

      const appChange = diff.changes.find((c) => c.path === 'src/app.py')!
      expect(appChange.kind).assertEqual('modified')
      expect(appChange.addedLines).assertEqual(2)
      expect(appChange.removedLines).assertEqual(1)
      expect(appChange.diffPreview.includes('-line2')).assertTrue()
      expect(appChange.diffPreview.includes('+line2_updated')).assertTrue()
      expect(appChange.diffPreview.includes('+line2_extra')).assertTrue()

      const displayLines = parseDiffPreviewLines(appChange.diffPreview)
      expect(displayLines.some((l) => l.kind === 'hunk')).assertTrue()
      expect(displayLines.some((l) => l.kind === 'add')).assertTrue()
      expect(displayLines.some((l) => l.kind === 'del')).assertTrue()

      const binChange = diff.changes.find((c) => c.path === 'assets/logo.png')!
      expect(binChange.binary).assertTrue()
      expect(binChange.kind).assertEqual('added')

      const zhText = summarizeWorkspaceChangesText(diff.changes, true)
      expect(zhText.includes('新增 2')).assertTrue()
      expect(zhText.includes('修改 1')).assertTrue()
      expect(zhText.includes('删除 1')).assertTrue()
    })

    it('merges_multi_step_file_changes_and_cancels_ephemeral_scratch_files', 0, () => {
      const step1 =
        '{"ok":true,"fileChanges":[' +
        '{"path":"scratch.tmp","kind":"added","binary":false,"addedLines":5,"removedLines":0,"diffPreview":"+tmp"},' +
        '{"path":"main.py","kind":"added","binary":false,"addedLines":10,"removedLines":0,"diffPreview":"+v1"}' +
        ']}'
      const step2 =
        '{"ok":true,"fileChanges":[' +
        '{"path":"scratch.tmp","kind":"deleted","binary":false,"addedLines":0,"removedLines":5,"diffPreview":"-tmp"},' +
        '{"path":"main.py","kind":"modified","binary":false,"addedLines":3,"removedLines":1,"diffPreview":"+v2"}' +
        ']}'

      const merged = extractWorkspaceChangesFromToolResults('seg_1', [step1, step2])
      expect(merged !== null).assertTrue()
      expect(merged!.changes.length).assertEqual(1)
      expect(merged!.changes[0].path).assertEqual('main.py')
      expect(merged!.changes[0].kind).assertEqual('added')
      expect(merged!.changes[0].addedLines).assertEqual(13)
      expect(merged!.changes[0].removedLines).assertEqual(1)

      const quickDiff = computeUnifiedTextDiff('a\nb\nc\n', 'a\nb2\nc\n')
      expect(quickDiff.addedLines).assertEqual(1)
      expect(quickDiff.removedLines).assertEqual(1)
    })

    it('parses_structured_unified_and_split_diff_rows_and_builtin_source_labels', 0, () => {
      const sample = [
        '@@ -10,4 +10,5 @@',
        ' let sum = 0;',
        '-for (let i = 0; i < n; i++) {',
        '+const limit = n;',
        '+for (let i = 0; i < limit; i++) {',
        '   sum += i;'
      ].join('\n')

      const structured = parseStructuredGitDiff(sample)
      expect(structured.length).assertEqual(5)
      expect(structured[0].type).assertEqual('context')
      expect(structured[0].oldLineNumber).assertEqual(10)
      expect(structured[0].newLineNumber).assertEqual(10)
      expect(structured[1].type).assertEqual('deletion')
      expect(structured[1].oldLineNumber).assertEqual(11)
      expect(structured[1].newLineNumber).assertEqual(0)
      expect(structured[2].type).assertEqual('addition')
      expect(structured[2].newLineNumber).assertEqual(11)
      expect(structured[3].type).assertEqual('addition')
      expect(structured[3].newLineNumber).assertEqual(12)

      const splitRows = buildSplitDiffRows(structured)
      expect(splitRows.length).assertEqual(4)
      expect(splitRows[1].leftType).assertEqual('deletion')
      expect(splitRows[1].rightType).assertEqual('addition')
      expect(splitRows[2].leftType).assertEqual('empty')
      expect(splitRows[2].rightType).assertEqual('addition')

      expect(inferDiffLanguageBadge('src/main.py')).assertEqual('PYTHON')
      expect(inferDiffLanguageBadge('config/data.json')).assertEqual('JSON')
      expect(isBuiltinToolSourceLabel('内置工具')).assertTrue()
      expect(isBuiltinToolSourceLabel('Built-in')).assertTrue()
      expect(isBuiltinToolSourceLabel('GitHub MCP')).assertFalse()
    })

    it('registers_arbitrary_input_attachments_and_exposes_them_under_virtual_attachments_dir', 0, async () => {
      const registry = getDocumentAttachmentRegistryService()
      const sessionId = 'test_session_attachments_mount'
      registry.clearSession(sessionId)

      const csvBase64 = new util.Base64Helper().encodeToStringSync(utf8Bytes('id,score\n1,98\n2,87\n'))
      const csvAtt = new MessageAttachment('file_csv_1', AttachmentType.FILE, 'scores.csv', '', 'text/csv', 19)
      csvAtt.base64Data = csvBase64

      const pyBase64 = new util.Base64Helper().encodeToStringSync(utf8Bytes('print("hello")\n'))
      const pyAtt = new MessageAttachment('file_py_1', AttachmentType.FILE, 'sub/dir:helper?.py', '', 'text/x-python', 15)
      pyAtt.base64Data = pyBase64

      const sandboxArtifact = new MessageAttachment('python_file_out_1', AttachmentType.FILE, 'out.pdf', '/tmp/out.pdf', 'application/pdf', 120)

      registry.registerAttachments(sessionId, [csvAtt, pyAtt, sandboxArtifact])
      const inputList = registry.listInputAttachments(sessionId)
      expect(inputList.length).assertEqual(2)
      expect(sanitizeAttachmentWorkspaceFileName('sub/dir:helper?.py', 'file_py_1')).assertEqual('helper_.py')

      const terminal = getWorkspaceTerminalService()
      const lsOpts = new WorkspaceTerminalExecutionOptions()
      lsOpts.sessionId = sessionId
      lsOpts.command = 'ls /attachments && head -n 2 /attachments/scores.csv && attachments list'
      const lsRes = await terminal.executeCommand(lsOpts)
      expect(lsRes.ok).assertTrue()
      expect(lsRes.stdout.includes('scores.csv')).assertTrue()
      expect(lsRes.stdout.includes('helper_.py')).assertTrue()
      expect(lsRes.stdout.includes('id,score')).assertTrue()
      expect(lsRes.stdout.includes('file_csv_1')).assertTrue()
      expect(lsRes.stdout.includes('out.pdf')).assertFalse()

      const roOpts = new WorkspaceTerminalExecutionOptions()
      roOpts.sessionId = sessionId
      roOpts.command = 'rm /attachments/scores.csv'
      const roRes = await terminal.executeCommand(roOpts)
      expect(roRes.ok).assertFalse()
      expect(roRes.stderr.includes('只读')).assertTrue()

      registry.clearSession(sessionId)
      terminal.resetSessionEnvironment(sessionId)
    })

    it('persists_stateful_cwd_env_aliases_chmod_shebang_and_virtual_linux_fs', 0, async () => {
      const terminal = getWorkspaceTerminalService()
      const sessionId = 'test_session_stateful_linux_env'
      terminal.resetSessionEnvironment(sessionId)

      const run = async (cmd: string) => {
        const opts = new WorkspaceTerminalExecutionOptions()
        opts.sessionId = sessionId
        opts.command = cmd
        return await terminal.executeCommand(opts)
      }

      const step1 = await run('mkdir -p src/utils && cd src/utils && export STAGE_ENV=staging && alias greet="echo hello_xcube"')
      expect(step1.ok).assertTrue()
      expect(terminal.getSessionCwd(sessionId)).assertEqual('/workspace/src/utils')

      const step2 = await run('pwd && echo "env=$STAGE_ENV" && greet')
      expect(step2.ok).assertTrue()
      expect(step2.stdout.includes('/workspace/src/utils')).assertTrue()
      expect(step2.stdout.includes('env=staging')).assertTrue()
      expect(step2.stdout.includes('hello_xcube')).assertTrue()

      const step3 = await run('cd /tmp && echo "temp_payload" > scratch.txt && cd - > /dev/null && pwd && cat /tmp/scratch.txt')
      expect(step3.ok).assertTrue()
      expect(step3.stdout.includes('/workspace/src/utils')).assertTrue()
      expect(step3.stdout.includes('temp_payload')).assertTrue()

      const step4 = await run([
        'cat << \'EOF\' > /workspace/run_task.sh',
        '#!/bin/bash',
        'echo "deployed:$1:$STAGE_ENV"',
        'EOF',
        'chmod +x /workspace/run_task.sh',
        '/workspace/run_task.sh v2.1',
        'uname -s && grep -q "ID=" /etc/os-release && head -n 1 /proc/cpuinfo'
      ].join('\n'))
      expect(step4.ok).assertTrue()
      expect(step4.stdout.includes('deployed:v2.1:staging')).assertTrue()
      expect(step4.stdout.includes('Linux')).assertTrue()

      terminal.resetSessionEnvironment(sessionId)
      expect(terminal.getSessionCwd(sessionId)).assertEqual('/workspace')
    })

    it('executes_full_posix_bash_control_flow_functions_arrays_subshells_and_expansions', 0, async () => {
      const terminal = getWorkspaceTerminalService()
      const sessionId = 'test_session_bash_language'
      terminal.resetSessionEnvironment(sessionId)

      const script = [
        'set -e',
        'calc_bonus() {',
        '  local base=$1',
        '  local mult=${2:-2}',
        '  echo $((base * mult + 5))',
        '}',
        'total=0',
        'for ((i=1; i<=3; i++)); do',
        '  total=$((total + $(calc_bonus $i 3)))',
        'done',
        'items=(alpha beta gamma)',
        'tag="release-2.4.1"',
        'ver=""',
        'if [[ "$tag" =~ ^release-([0-9]+)\\.([0-9]+) ]]; then',
        '  ver="${BASH_REMATCH[1]}.${BASH_REMATCH[2]}"',
        'fi',
        '(cd /tmp && export SUB_ONLY=1)',
        'label="${UNSET_VAR:-fallback}"',
        'replaced="${tag/release/v}"',
        'sum_csv=0',
        'while IFS=, read -r name val; do',
        '  case "$name" in',
        '    a|b) sum_csv=$((sum_csv + val)) ;;',
        '    *) ;;',
        '  esac',
        'done << \'CSV\'',
        'a,10',
        'b,25',
        'c,99',
        'CSV',
        'echo "total=$total count=${#items[@]} second=${items[1]} ver=$ver pwd=$(pwd) sub=${SUB_ONLY:-none} label=$label rep=$replaced csv=$sum_csv"'
      ].join('\n')

      const opts = new WorkspaceTerminalExecutionOptions()
      opts.sessionId = sessionId
      opts.command = script
      const res = await terminal.executeCommand(opts)
      expect(res.ok).assertTrue()
      expect(res.stdout.trim()).assertEqual(
        'total=33 count=3 second=beta ver=2.4 pwd=/workspace sub=none label=fallback rep=v-2.4.1 csv=35'
      )

      terminal.resetSessionEnvironment(sessionId)
    })

    it('runs_structured_data_and_stream_tools_awk_jq_yq_patch_find_xargs_bc_crypto', 0, async () => {
      const terminal = getWorkspaceTerminalService()
      const sessionId = 'test_session_cli_suite'
      terminal.resetSessionEnvironment(sessionId)

      const script = [
        'cat << \'EOF\' > metrics.csv',
        'service,latency',
        'auth,12.5',
        'gateway,27.5',
        'EOF',
        'awk_out=$(awk -F, \'NR>1 {sum+=$2} END {printf "%.1f", sum}\' metrics.csv)',
        'jq_out=$(echo \'{"items":[{"name":"a","score":85},{"name":"b","score":96}]}\' | jq -r \'.items[] | select(.score >= 90) | "\\(.name)=\\(.score)"\')',
        'cat << \'EOF\' > config.yaml',
        'server:',
        '  host: 127.0.0.1',
        '  port: 8080',
        'EOF',
        'yq -i \'.server.port = 9090\' config.yaml',
        'yq_port=$(yq -r \'.server.port\' config.yaml)',
        'printf "alpha\\nbeta\\ngamma\\n" > v1.txt',
        'printf "alpha\\nbeta_patched\\ngamma\\n" > v2.txt',
        'diff -u v1.txt v2.txt > update.patch || true',
        'patch -s v1.txt < update.patch',
        'patched_line=$(sed -n \'2p\' v1.txt)',
        'xargs_out=$(seq 1 3 | xargs echo)',
        'bc_out=$(bc <<< "scale=2; 7/2")',
        'b64_out=$(printf "xcube-linux" | base64 | base64 -d)',
        'hex_out=$(printf "OK" | xxd -p | xxd -r -p)',
        'sha256sum v1.txt > v1.sha256',
        'sha256sum -c v1.sha256 > /dev/null',
        'find_cnt=$(find . -maxdepth 1 -name "*.txt" | wc -l | tr -d " ")',
        'echo "awk=$awk_out jq=$jq_out yq=$yq_port patch=$patched_line xargs=$xargs_out bc=$bc_out b64=$b64_out hex=$hex_out txt=$find_cnt"'
      ].join('\n')

      const opts = new WorkspaceTerminalExecutionOptions()
      opts.sessionId = sessionId
      opts.command = script
      const res = await terminal.executeCommand(opts)
      expect(res.ok).assertTrue()
      expect(res.stdout.trim()).assertEqual(
        'awk=40.0 jq=b=96 yq=9090 patch=beta_patched xargs=1 2 3 bc=3.50 b64=xcube-linux hex=OK txt=2'
      )

      terminal.resetSessionEnvironment(sessionId)
    })

    it('packs_and_extracts_tar_gz_and_zip_archives_and_manages_git_workflow', 0, async () => {
      const terminal = getWorkspaceTerminalService()
      const sessionId = 'test_session_archive_and_git'
      terminal.resetSessionEnvironment(sessionId)

      const archiveScript = [
        'set -e',
        'mkdir -p pkg/nested',
        'echo "root_doc" > pkg/readme.txt',
        'echo "nested_payload" > pkg/nested/data.txt',
        'tar -czf release.tar.gz pkg',
        'mkdir -p out_tar out_zip',
        'tar -xzf release.tar.gz -C out_tar',
        'zip -rq release.zip pkg',
        'unzip -q release.zip -d out_zip',
        'echo "tar=$(cat out_tar/pkg/nested/data.txt) zip=$(cat out_zip/pkg/readme.txt)"'
      ].join('\n')

      const archOpts = new WorkspaceTerminalExecutionOptions()
      archOpts.sessionId = sessionId
      archOpts.command = archiveScript
      const archRes = await terminal.executeCommand(archOpts)
      expect(archRes.ok).assertTrue()
      expect(archRes.stdout.trim()).assertEqual('tar=nested_payload zip=root_doc')

      const gitScript = [
        'set -e',
        'mkdir -p repo && cd repo',
        'git init -b main > /dev/null',
        'git config user.name "XCube Dev"',
        'git config user.email "dev@xcube.local"',
        'echo "v1" > app.txt',
        'git add app.txt',
        'git commit -m "initial commit" > /dev/null',
        'git checkout -b feature > /dev/null 2>&1',
        'echo "v2_feature" > app.txt',
        'echo "extra" > extra.txt',
        'git add .',
        'git commit -m "feature work" > /dev/null',
        'git checkout main > /dev/null 2>&1',
        'git merge feature > /dev/null',
        'echo "dirty_wip" >> app.txt',
        'git stash push -m "wip" > /dev/null',
        'clean_val=$(cat app.txt)',
        'git stash pop > /dev/null',
        'popped_lines=$(wc -l < app.txt | tr -d " ")',
        'commits=$(git log --oneline | wc -l | tr -d " ")',
        'echo "clean=$clean_val extra=$(cat extra.txt) lines=$popped_lines commits=$commits"'
      ].join('\n')

      const gitOpts = new WorkspaceTerminalExecutionOptions()
      gitOpts.sessionId = sessionId
      gitOpts.command = gitScript
      const gitRes = await terminal.executeCommand(gitOpts)
      expect(gitRes.ok).assertTrue()
      expect(gitRes.stdout.trim()).assertEqual('clean=v2_feature extra=extra lines=2 commits=2')

      terminal.resetSessionEnvironment(sessionId)
    })

    it('exposes_native_system_fonts_under_usr_share_fonts_and_supports_fc_list_and_fc_match', 0, async () => {
      const fontRegistry = getSystemFontRegistryService()
      const terminal = getWorkspaceTerminalService()
      const sessionId = 'test_session_native_system_fonts'
      terminal.resetSessionEnvironment(sessionId)

      const makeMockFont = (name: string, family: string, subfamily: string, weight: number): SandboxFontEntry => {
        const f = new SandboxFontEntry()
        f.fileName = name
        f.sourceKind = 'system'
        f.hostPath = ''
        f.virtualPath = `${VIRTUAL_SYSTEM_FONTS_DIR}/${name}`
        f.nativeAliasPath = `${VIRTUAL_NATIVE_SYSTEM_FONTS_DIR}/${name}`
        f.url = `https://python-fonts.xcube.invalid/system/${name}`
        f.family = family
        f.subfamily = subfamily
        f.fullName = `${family} ${subfamily}`
        f.postScriptName = name.replace(/\.ttf$/, '')
        f.weight = weight
        f.isCjk = true
        f.size = 1024
        return f
      }

      fontRegistry.registerTestSystemFonts([
        makeMockFont('HarmonyOS_Sans_SC.ttf', 'HarmonyOS Sans SC', 'Regular', 400),
        makeMockFont('HarmonyOS_Sans_SC_Medium.ttf', 'HarmonyOS Sans SC', 'Medium', 500),
        makeMockFont('HarmonyOS_Sans_SC_Bold.ttf', 'HarmonyOS Sans SC', 'Bold', 700)
      ])

      try {
        const manifest = fontRegistry.buildManifestPayload()
        expect(manifest.defaultSansRegular).assertEqual('/usr/share/fonts/system/HarmonyOS_Sans_SC.ttf')
        expect(manifest.defaultSansMedium).assertEqual('/usr/share/fonts/system/HarmonyOS_Sans_SC_Medium.ttf')
        expect(manifest.defaultSansBold).assertEqual('/usr/share/fonts/system/HarmonyOS_Sans_SC_Bold.ttf')

        const cmdOpts = new WorkspaceTerminalExecutionOptions()
        cmdOpts.sessionId = sessionId
        cmdOpts.command = [
          'set -e',
          'ls /usr/share/fonts/system | grep -q "HarmonyOS_Sans_SC.ttf"',
          'ls /system/fonts | grep -q "HarmonyOS_Sans_SC_Medium.ttf"',
          'ls /usr/share/fonts/xcube | grep -q "JetBrainsMono-Regular.ttf"',
          'm_sans=$(fc-match --format="%{file}" "HarmonyOS Sans SC")',
          'm_med=$(fc-match --format="%{file}" "HarmonyOS Sans SC:weight=medium")',
          'm_mono=$(fc-match --format="%{family}" monospace)',
          'zh_cnt=$(fc-list :lang=zh | grep -c "HarmonyOS Sans SC")',
          'cp /usr/share/fonts/system/HarmonyOS_Sans_SC.ttf /workspace/copied_hmos.ttf',
          'copied=$(cat /workspace/copied_hmos.ttf)',
          'echo "sans=$m_sans med=$m_med mono=$m_mono zh=$zh_cnt copied=$copied"'
        ].join('\n')

        const res = await terminal.executeCommand(cmdOpts)
        expect(res.ok).assertTrue()
        expect(res.stdout.trim()).assertEqual(
          'sans=/usr/share/fonts/system/HarmonyOS_Sans_SC.ttf ' +
          'med=/usr/share/fonts/system/HarmonyOS_Sans_SC_Medium.ttf ' +
          'mono=JetBrains Mono zh=3 copied=MOCK_FONT:HarmonyOS_Sans_SC.ttf'
        )

        const roOpts = new WorkspaceTerminalExecutionOptions()
        roOpts.sessionId = sessionId
        roOpts.command = 'rm /usr/share/fonts/system/HarmonyOS_Sans_SC.ttf'
        const roRes = await terminal.executeCommand(roOpts)
        expect(roRes.ok).assertFalse()
        expect(roRes.stderr.includes('只读')).assertTrue()
      } finally {
        fontRegistry.clearTestSystemFonts()
        terminal.resetSessionEnvironment(sessionId)
      }
    })

    it('writes_heredoc_and_redirection_files_safely_including_empty_strings', 0, async () => {
      const emptyBytes = encodeUtf8Bytes('')
      expect(emptyBytes.byteLength).assertEqual(0)
      expect(encodeUtf8Bytes('hello').byteLength).assertEqual(5)

      const terminal = getWorkspaceTerminalService()
      const sessionId = 'test_session_redir_and_heredoc_writes'
      terminal.resetSessionEnvironment(sessionId)
      try {
        const opts = new WorkspaceTerminalExecutionOptions()
        opts.sessionId = sessionId
        opts.command = [
          'set -e',
          "cat > /tmp/verify.py << 'EOF'",
          'def add(a, b):',
          '    return a + b',
          'print(add(1, 2))',
          'EOF',
          "echo 'print(42)' > /tmp/t1.py",
          'printf "line1\\nline2\\n" > /tmp/p.txt',
          'printf "" > /tmp/empty.txt',
          'echo "extra" >> /tmp/p.txt',
          'wc -c /tmp/verify.py /tmp/t1.py /tmp/p.txt /tmp/empty.txt'
        ].join('\n')

        const res = await terminal.executeCommand(opts)
        expect(res.ok).assertTrue()
        expect(res.stderr).assertEqual('')
        expect(res.stdout.includes('def add')).assertFalse()
        expect(res.stdout.includes('/tmp/verify.py')).assertTrue()
        expect(res.stdout.includes('0 /tmp/empty.txt')).assertTrue()

        const readOpts = new WorkspaceTerminalExecutionOptions()
        readOpts.sessionId = sessionId
        readOpts.command = 'cat /tmp/verify.py && echo "---" && cat /tmp/t1.py && echo "---" && cat /tmp/p.txt'
        const readRes = await terminal.executeCommand(readOpts)
        expect(readRes.ok).assertTrue()
        expect(readRes.stdout).assertEqual(
          'def add(a, b):\n    return a + b\nprint(add(1, 2))\n---\nprint(42)\n---\nline1\nline2\nextra\n'
        )
      } finally {
        terminal.resetSessionEnvironment(sessionId)
      }
    })
  })
}
