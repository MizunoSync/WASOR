import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const root=new URL('../../',import.meta.url)
const read=name=>readFileSync(new URL(name,root),'utf8').replaceAll('\r','')
const chat=read('CompatibleScripts/Chathub.lua')
  .replace('ScreenGui.Name = "ChatRoom"','ScreenGui.Name = "WASORLocalChatRoom"')
  .replace('chatroom_exec_history.json','wasor_local_chat_history.json')
  .replace('if VH.UI.setChatStatus then VH.UI.setChatStatus("Connected") end',
    'VH.UI.setChatStatus("Connected as "..Username.." • "..(Net.wsReady and "WebSocket" or "HTTP"))')
const module=read('Modules/Misc/NetworkChatHub.lua')
  .replace('local VH = _G.WASOR', '')
  .replace('local State, UI = VH.State, VH.UI', 'local State = VH.State')
  .replace('local S = State.S', '')
  .replace('chat-guest-v1.json','chat-local-test-v1.json')
  .replace(/            local source = VH\.readChatHub\(\)[\s\S]*?            run\(config\)/,
    '            if enabled() then openLocalChat(config) end')
const shell=read('wasor-chathub/scripts/local-shell.luau')
const output=shell.replace('-- INSERT CLIENT',()=>`local function openLocalChat(...)\n${chat}\nend\ndo\n${module}\nend`)
assert(output.includes('openLocalChat(config)') && output.includes('chat-local-test-v1.json'))
assert(!/github\.com|githubusercontent|loadstring\(|cfk[_]|sb[_]secret[_]|chat-guest-v1\.json|VH\.readChatHub/i.test(output))
writeFileSync(new URL('WASOR ChatHub Local.lua',root),output)
