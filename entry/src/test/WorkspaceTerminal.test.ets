import { util } from '@kit.ArkTS'
import { describe, expect, it } from '@ohos/hypium'
import { AttachmentType, MessageAttachment } from '../main/ets/models/ChatModels'
import { getDocumentAttachmentRegistryService } from '../main/ets/services/DocumentAttachmentRegistryService'
import {
  getWorkspaceTerminalService,
  looksLikeRawPythonScript,
  parseVirtualShellScript,
  sanitizeAttachmentWorkspaceFileName,
  WorkspaceTerminalExecutionOptions
} from '../main/ets/services/WorkspaceTerminalService'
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
    })
  })
}
