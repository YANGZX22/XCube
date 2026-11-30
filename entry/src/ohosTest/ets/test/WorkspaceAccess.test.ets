import { util } from '@kit.ArkTS'
import { socket } from '@kit.NetworkKit'
import { abilityDelegatorRegistry } from '@kit.TestKit'
import { describe, expect, it } from '@ohos/hypium'
import { PYTHON_SANDBOX_TOOL_ID, registerBuiltinTools } from '../../../main/ets/config/BuiltinTools'
import { ToolCall, ToolResult } from '../../../main/ets/models/ChatModels'
import { getPythonWorkspaceService } from '../../../main/ets/services/PythonWorkspaceService'
import { getToolExecutionService, ToolApprovalResult } from '../../../main/ets/services/ToolExecutionService'
import { ToolExecutionContext } from '../../../main/ets/services/ToolRegistry'

let callSequence = 0

function workspaceCall(sessionId: string, args: string): Promise<ToolResult> {
  const callId = 'test-' + (++callSequence)
  const context = new ToolExecutionContext(sessionId, callId)
  return getToolExecutionService().executeToolCall(
    new ToolCall(callId, PYTHON_SANDBOX_TOOL_ID, args), [PYTHON_SANDBOX_TOOL_ID], context)
}

export default function workspaceAccessTest() {
  describe('WorkspaceAccess', () => {
    it('grants_only_the_requesting_conversation_and_saves_exact_downloaded_bytes', 0, async () => {
      const workspace = getPythonWorkspaceService()
      workspace.initialize(abilityDelegatorRegistry.getAbilityDelegator().getAppContext())
      registerBuiltinTools()
      const id = 'workspace-access-test-' + Date.now()
      const other = id + '-other'
      let approve = false
      let prompts = 0
      const release = getToolExecutionService().setApprovalCallback(async (_call, _tool, sessionId) => {
        expect(sessionId).assertEqual(id)
        prompts++
        return approve ? ToolApprovalResult.approve() : ToolApprovalResult.reject()
      })
      const server = socket.constructTCPSocketServerInstance()
      await server.listen({ address: '127.0.0.1', port: 0 })
      const address = await server.getLocalAddress()
      let requests = 0
      let revokeOnRequest = false
      server.on('connect', (connection: socket.TCPSocketConnection) => {
        connection.on('message', async () => {
          requests++
          if (revokeOnRequest) {
            workspace.setFullAccess(id, false)
            workspace.setFullAccess(id, true)
            await connection.close()
            return
          }
          const header = new util.TextEncoder().encodeInto('HTTP/1.1 200 OK\r\nContent-Length: 4\r\nConnection: close\r\n\r\n')
          const bytes = new Uint8Array(header.length + 4)
          bytes.set(header)
          bytes.set([0, 255, 15, 66], header.length)
          await connection.send({ data: bytes.buffer })
          await connection.close()
        })
      })
      const download = JSON.stringify({ action: 'download_file', url: 'http://127.0.0.1:' + address.port + '/file',
        path: 'data/no-extension', fullAccess: true })
      const request = JSON.stringify({ action: 'request_full_access', reason: 'Download a test fixture' })
      try {
        expect((await workspaceCall(id, download)).isError).assertTrue()
        expect((await workspaceCall(id, request)).isError).assertTrue()
        expect(workspace.hasFullAccess(id)).assertFalse()
        approve = true
        expect((await workspaceCall(id, JSON.stringify(request))).isError).assertFalse()
        expect((await workspaceCall(id, request)).isError).assertFalse()
        expect(prompts).assertEqual(2)
        expect(workspace.listFiles(id).length).assertEqual(0)
        expect((await workspaceCall(other, download)).isError).assertTrue()
        expect(requests).assertEqual(0)
        const saved = await workspaceCall(id, download)
        expect(saved.isError).assertFalse()
        expect(workspace.readBytes(id, 'data/no-extension').join(',')).assertEqual('0,255,15,66')
        expect(requests).assertEqual(1)
        workspace.setFullAccess(id, false)
        expect((await workspaceCall(id, download)).isError).assertTrue()
        expect(requests).assertEqual(1)
        workspace.setFullAccess(id, true)
        revokeOnRequest = true
        expect((await workspaceCall(id, download.replace('data/no-extension', 'partial.bin'))).isError).assertTrue()
        expect(workspace.listFiles(id).length).assertEqual(1)
      } finally {
        release()
        await server.close()
        workspace.completeSessionDeletion(id)
        workspace.completeSessionDeletion(other)
      }
    })
  })
}
