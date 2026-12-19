--[[
Plugin Name: Notes Manager Pro V1.1
Author: Hafiz Khair Din
Version: 1.1
Description: Advanced Smart Paging for Urdu Books
--]]
require "import"
import "android.app.*"
import "android.widget.*"
import "android.view.*"
import "java.io.*"
import "android.content.*"
import "android.speech.tts.*"
import "java.util.Locale"
import "android.text.InputType"
import "android.os.Bundle"
import "java.util.HashMap"
import "android.media.AudioTrack"
import "android.media.AudioFormat"
import "android.media.AudioManager"
import "android.net.Uri"
import "android.provider.MediaStore"
import "android.util.Base64"
import "java.net.*"
import "org.json.*"

-- Auto Update Imports
import "com.androlua.Http"
import "android.os.*"

local context = activity or service
local mainHandler = Handler(Looper.getMainLooper())

local function runOnUI(fn)
    mainHandler.post(Runnable{
        run = function()
            pcall(fn)
        end
    })
end

local function showToast(msg)
    runOnUI(function()
        Toast.makeText(context, tostring(msg), Toast.LENGTH_SHORT).show()
    end)
end

-- Auto Update Variables
local CURRENT_VERSION = "1.1"
local VERSION_URL = "https://raw.githubusercontent.com/hafizkhairdeen872-oss/notes-manager-/main/Version"
local UPDATE_CODE_URL = "https://raw.githubusercontent.com/hafizkhairdeen872-oss/notes-manager-/main/main.lua"
local PLUGIN_PATH = "/storage/emulated/0/解说/Plugins/Notes Manager create by Hafiz khairdeen/main.lua"
local updateInProgress = false

pcall(function()
    Http.setConnTimeout(60000)
    Http.setReadTimeout(60000)
end)

function trim(s)
    if s == nil then return "" end
    return tostring(s):gsub("^%s*(.-)%s*$", "%1")
end

function showUpdateErrorDialog(title, message)
    mainHandler.post(Runnable({
        run = function()
            local errorDialog = LuaDialog(context)
            errorDialog.setTitle(title)
            errorDialog.setMessage(message)
            errorDialog.setButton("OK", function()
                errorDialog.dismiss()
            end)
            errorDialog.show()
        end
    }))
end

function checkUpdate()
    if updateInProgress then return end
    
    local timestamp = tostring(os.time())
    Http.get(VERSION_URL .. "?t=" .. timestamp, function(code, response)
        if code == 200 and response then
            local onlineVersion = trim(response)
            if onlineVersion ~= CURRENT_VERSION then
                Http.get(UPDATE_CODE_URL .. "?t=" .. timestamp, function(code2, mainCode)
                    if code2 == 200 and mainCode and trim(mainCode) ~= "" then
                        mainHandler.post(Runnable({
                            run = function()
                                local updateAlertDlg = LuaDialog(context)
                                updateAlertDlg.setTitle("Update Available!")
                                updateAlertDlg.setMessage("A new version (" .. onlineVersion .. ") is available.\nCurrent version: " .. CURRENT_VERSION .. "\n\nWould you like to update now?")
                                updateAlertDlg.setButton("Update Now", function()
                                    updateAlertDlg.dismiss()
                                    performUpdate(mainCode, onlineVersion)
                                end)
                                updateAlertDlg.setButton2("Later", function()
                                    updateAlertDlg.dismiss()
                                end)
                                updateAlertDlg.show()
                            end
                        }))
                    end
                end)
            end
        end
    end)
end

function performUpdate(mainCode, onlineVersion)
    if not mainCode or trim(mainCode) == "" then
        showUpdateErrorDialog("Update Failed", "Main plugin code is empty.")
        return
    end
    
    updateInProgress = true
    
    local function updateProcess()
        local success = false
        local tempPath = PLUGIN_PATH .. ".temp_update"
        local f = io.open(tempPath, "w")
        if f then
            f:write(mainCode)
            f:close()
            
            local fileExists = io.open(PLUGIN_PATH, "r")
            if fileExists then
                fileExists:close()
                local delSuccess = pcall(function() os.remove(PLUGIN_PATH) end)
                if delSuccess then
                    local renameSuccess = pcall(function() os.rename(tempPath, PLUGIN_PATH) end)
                    if renameSuccess then success = true end
                end
            else
                local renameSuccess = pcall(function() os.rename(tempPath, PLUGIN_PATH) end)
                if renameSuccess then success = true end
            end
            
            if not success then pcall(function() os.remove(tempPath) end) end
        end
        
        if success then
            updateInProgress = false
            mainHandler.post(Runnable({
                run = function()
                    local successDialog = LuaDialog(context)
                    successDialog.setTitle("Update Successful")
                    successDialog.setMessage("Plugin successfully updated to version " .. onlineVersion .. ".\n\nPlease close and restart the plugin.")
                    successDialog.setButton("OK", function()
                        successDialog.dismiss()
                        if service then service.stop() end
                    end)
                    successDialog.show()
                end
            }))
        else
            updateInProgress = false
            showUpdateErrorDialog("Update Failed", "Update failed. Please try again.")
        end
    end
    
    local updateThread = Thread(luajava.bindClass("java.lang.Runnable"){
        run = updateProcess
    })
    updateThread.start()
end

-- Built-in Book Page Turn Sound
local function play_page_turn_sound()
    Thread(luajava.bindClass("java.lang.Runnable"){
        run = function()
            pcall(function()
                local sampleRate = 16000
                local numSamples = math.floor(sampleRate * 0.22)
                local shortArray = luajava.newArray(luajava.bindClass("java.lang.Short").TYPE, numSamples)
                local prevNoise = 0
                local lpNoise = 0
                for i = 0, numSamples - 1 do
                    local t = i / numSamples
                    local env = 0
                    if t < 0.25 then
                        env = t / 0.25
                    elseif t < 0.65 then
                        env = 1.0 - 0.35 * ((t - 0.25) / 0.40)
                    else
                        env = 0.65 * (1.0 - (t - 0.65) / 0.35)
                    end
                    local white = (math.random() * 2.0 - 1.0)
                    local hp = white - 0.65 * prevNoise
                    prevNoise = white
                    lpNoise = lpNoise + 0.35 * (hp - lpNoise)
                    local sample = math.floor(lpNoise * env * 14000)
                    if sample > 32767 then sample = 32767 elseif sample < -32768 then sample = -32768 end
                    shortArray[i] = sample
                end
                local track = AudioTrack(
                    AudioManager.STREAM_MUSIC,
                    sampleRate,
                    AudioFormat.CHANNEL_OUT_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    numSamples * 2,
                    AudioTrack.MODE_STATIC
                )
                track.write(shortArray, 0, numSamples)
                track.play()
                Thread.sleep(260)
                track.stop()
                track.release()
            end)
        end
    }).start()
end

local basePath = "/sdcard/JieshuoNotes/"
local configPath = basePath .. "config.dat"
local posPath = basePath .. "positions.dat"

if not File(basePath).exists() then File(basePath).mkdirs() end

local currentPath = basePath
local charLimit = 1500
local tts_obj = nil
local saved_engine = nil
local saved_lang = "Default"
local saved_voice = "Default"
local saved_speed = "1.0"
local saved_remember_page = "true"
local lastReadPos = 0
local tempResumePos = 0 
local globalPositions = {}

function load_positions()
  local f = io.open(posPath, "r")
  if f then
    for line in f:lines() do
      local name, page, pos = line:match("^(.*)|(%d+)|(%d+)$")
      if name then
        globalPositions[name] = {page = tonumber(page), pos = tonumber(pos)}
      else
        local oldName, oldPos = line:match("^(.*)|(%d+)$")
        if oldName then
          globalPositions[oldName] = {page = 1, pos = tonumber(oldPos)}
        end
      end
    end
    f:close()
  end
end

function save_position(fileName, page, pos)
  if saved_remember_page ~= "true" then return end
  globalPositions[fileName] = {page = page or 1, pos = pos or 0}
  local f = io.open(posPath, "w")
  if f then
    for k, v in pairs(globalPositions) do
      f:write(k .. "|" .. (v.page or 1) .. "|" .. (v.pos or 0) .. "\n")
    end
    f:close()
  end
end

load_positions()

local function tts_speak(text)
  if not tts_obj or not text or text == "" then return end
  local ut_id = "id" .. os.clock()
  pcall(function()
    local params = Bundle()
    params.putString(TextToSpeech.Engine.KEY_PARAM_UTTERANCE_ID, ut_id)
    tts_obj.speak(text, TextToSpeech.QUEUE_FLUSH, params, ut_id)
  end)
end

function load_config()
  local f = io.open(configPath, "r")
  if f then
    saved_engine = f:read("*l")
    saved_lang = f:read("*l")
    saved_voice = f:read("*l")
    saved_speed = f:read("*l") or "1.0"
    local rem = f:read("*l")
    if rem ~= nil then saved_remember_page = rem end
    f:close()
  end
end
load_config()

local playNextPage = nil 

function init_tts(engine_name)
  if tts_obj then tts_obj.stop(); tts_obj.shutdown() end
  tts_obj = TextToSpeech(service, TextToSpeech.OnInitListener{
    onInit=function(status)
      if status == TextToSpeech.SUCCESS then
        apply_tts_settings()
        tts_obj.setOnUtteranceProgressListener(UtteranceProgressListener{
          onRangeStart=function(utteranceId, start, _end, frame)
            lastReadPos = start 
          end,
          onDone=function(utteranceId)
            if playNextPage then playNextPage() end
          end
        })
      end
    end
  }, engine_name)
end

function apply_tts_settings()
  if tts_obj then
    if saved_lang and saved_lang ~= "Default" then
      local lang_code = saved_lang:match("%((.-)%)") or saved_lang
      tts_obj.setLanguage(Locale(lang_code))
    end
    if saved_speed then
      tts_obj.setSpeechRate(tonumber(saved_speed))
    end
    if saved_voice and saved_voice ~= "Default" then
      local voices = tts_obj.getVoices()
      if voices then
        local it = voices.iterator()
        while it.hasNext() do
          local v = it.next()
          if tostring(v.getName()) == saved_voice then
            tts_obj.setVoice(v)
            break
          end
        end
      end
    end
  end
end

init_tts(saved_engine)
-- ==========================================
-- PDF Text Extractor (Gemini AI - Low RAM Streaming & Live Auto-Save)
-- ==========================================
local pdfPrefs = context.getSharedPreferences("NotesManager_PDF_Plugin", 0)
local savedApiKey = pdfPrefs.getString("api_key", "")
local savedModel = pdfPrefs.getString("model", "gemini-3.5-flash")

local selectedPdfPath = nil
local selectedPdfName = nil
local selectedLanguage = "Default Language"
local isProcessingPdf = false

local languagesList = {
  "Default Language",
  "Urdu (اردو)",
  "English",
  "Arabic (العربية)",
  "Hindi (हिन्दी)",
  "Punjabi (پنجابی)",
  "Pashto (پښتو)",
  "Sindhi (سنڌي)",
  "Saraiki (سرائیکی)",
  "Balochi (بلوچی)",
  "Persian (فارسی)",
  "Turkish (Türkçe)",
  "Bengali (বাংলা)",
  "Tamil (தமிழ்)",
  "Telugu (తెలుగు)",
  "Marathi (मराठी)",
  "Gujarati (ગુજરાતી)",
  "Malayalam (മലയാളം)",
  "Kannada (ಕನ್ನಡ)",
  "Spanish (Español)",
  "French (Français)",
  "German (Deutsch)",
  "Italian (Italiano)",
  "Portuguese (Português)",
  "Russian (Русский)",
  "Ukrainian (Українська)",
  "Polish (Polski)",
  "Dutch (Nederlands)",
  "Swedish (Svenska)",
  "Norwegian (Norsk)",
  "Danish (Dansk)",
  "Finnish (Suomi)",
  "Greek (Ελληνικά)",
  "Czech (Čeština)",
  "Romanian (Română)",
  "Hungarian (Magyar)",
  "Hebrew (עברית)",
  "Chinese Simplified (简体中文)",
  "Chinese Traditional (繁體中文)",
  "Japanese (日本語)",
  "Korean (한국어)",
  "Indonesian (Bahasa Indonesia)",
  "Malay (Bahasa Melayu)",
  "Thai (ไทย)",
  "Vietnamese (Tiếng Việt)",
  "Filipino (Tagalog)",
  "Swahili (Kiswahili)",
  "Amharic (አማርኛ)",
  "Somali (Soomaali)",
  "Uzbek (Oʻzbek)",
  "Kazakh (Қазақ)",
  "Azerbaijani (Azərbaycan)",
  "Nepali (नेपाली)",
  "Sinhala (සිංහල)",
  "Burmese (မြန်မာ)"
}

local modelsList = {
  "gemini-3.5-flash",
  "gemini-3.5-pro",
  "gemini-2.5-flash",
  "gemini-2.5-pro",
  "gemini-2.0-flash"
}

local function scanAllPdfs()
  local pdfFiles = {}
  local seenPaths = {}

  pcall(function()
    local uri = MediaStore.Files.getContentUri("external")
    local projection = String{"_data", "_display_name"}
    local selection = "mime_type = ? OR _data LIKE ?"
    local selectionArgs = String{"application/pdf", "%.pdf"}
    local cursor = context.getContentResolver().query(uri, projection, selection, selectionArgs, "date_modified DESC")
    if cursor then
      local dataIdx = cursor.getColumnIndex("_data")
      local nameIdx = cursor.getColumnIndex("_display_name")
      while cursor.moveToNext() do
        local path = (dataIdx >= 0) and cursor.getString(dataIdx) or nil
        if path and path ~= "" and not seenPaths[path] then
          local f = File(path)
          if f.exists() and f.isFile() then
            seenPaths[path] = true
            local fname = (nameIdx >= 0) and cursor.getString(nameIdx) or nil
            if not fname or fname == "" then
              fname = f.getName()
            end
            table.insert(pdfFiles, {
              name = fname,
              path = path
            })
          end
        end
      end
      cursor.close()
    end
  end)

  if #pdfFiles == 0 then
    local root = Environment.getExternalStorageDirectory()
    local quickDirs = {
      root,
      File(root, "Download"),
      File(root, "Documents"),
      File(root, "WhatsApp/Media/WhatsApp Documents"),
      File(root, "Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Documents"),
      File(root, "Telegram/Telegram Documents")
    }
    for _, dir in ipairs(quickDirs) do
      if dir and dir.exists() and dir.canRead() then
        local files = dir.listFiles()
        if files then
          for i = 0, #files - 1 do
            local f = files[i]
            if f.isFile() and f.getName():lower():sub(-4) == ".pdf" then
              local p = f.getAbsolutePath()
              if not seenPaths[p] then
                seenPaths[p] = true
                table.insert(pdfFiles, {
                  name = f.getName(),
                  path = p
                })
              end
            end
          end
        end
      end
    end
  end

  return pdfFiles
end

local function postJsonRequest(urlString, jsonBody)
  local url = URL(urlString)
  local conn = url.openConnection()
  conn.setRequestMethod("POST")
  conn.setRequestProperty("Content-Type", "application/json; charset=UTF-8")
  conn.setConnectTimeout(30000)
  conn.setReadTimeout(120000)
  conn.setDoOutput(true)

  local osStream = conn.getOutputStream()
  local writer = OutputStreamWriter(osStream, "UTF-8")
  writer.write(jsonBody)
  writer.flush()
  writer.close()
  osStream.close()

  local code = conn.getResponseCode()
  local stream = (code >= 200 and code < 300) and conn.getInputStream() or conn.getErrorStream()
  local reader = BufferedReader(InputStreamReader(stream, "UTF-8"))
  local sb = StringBuilder()
  local line = reader.readLine()
  while line ~= nil do
    sb.append(line)
    line = reader.readLine()
  end
  reader.close()
  conn.disconnect()
  return code, sb.toString()
end

-- کم میموری (Low RAM) اسٹریمنگ: PDF کو 6KB ٹکڑوں میں بھیج کر ساتھ ساتھ TXT میں محفوظ کرنا
local function streamPdfAndSave(urlString, filePath, instructionText, saveFilePath, onProgress)
  local file = File(filePath)
  if file.length() > 25 * 1024 * 1024 then
    return 0, "", "File size exceeds 25MB limit."
  end

  local url = URL(urlString)
  local conn = url.openConnection()
  conn.setRequestMethod("POST")
  conn.setRequestProperty("Content-Type", "application/json; charset=UTF-8")
  conn.setConnectTimeout(30000)
  conn.setReadTimeout(120000)
  conn.setDoOutput(true)
  conn.setChunkedStreamingMode(0)

  local osStream = conn.getOutputStream()
  local quotedInstruction = JSONObject.quote(instructionText)
  local prefix = '{"contents":[{"parts":[{"text":' .. quotedInstruction .. '},{"inline_data":{"mime_type":"application/pdf","data":"'
  osStream.write(String(prefix).getBytes("UTF-8"))

  local fis = FileInputStream(file)
  local chunkSize = 6144 -- 3 کا مضرب تاکہ Base64 بالکل درست بنے
  local buffer = byte[chunkSize]

  local okWrite, writeErr = pcall(function()
    while true do
      local filled = 0
      while filled < chunkSize do
        local r = fis.read(buffer, filled, chunkSize - filled)
        if r == -1 then break end
        filled = filled + r
      end
      if filled > 0 then
        local encoded = Base64.encode(buffer, 0, filled, Base64.NO_WRAP)
        osStream.write(encoded)
      end
      if filled < chunkSize then break end
    end
  end)

  pcall(function() fis.close() end)

  if not okWrite then
    pcall(function() osStream.close() end)
    pcall(function() conn.disconnect() end)
    return 0, "", tostring(writeErr)
  end

  local suffix = '"}}]}]}'
  osStream.write(String(suffix).getBytes("UTF-8"))
  osStream.flush()
  osStream.close()

  local code = conn.getResponseCode()
  if code < 200 or code >= 300 then
    local errStream = conn.getErrorStream()
    local errMsg = ""
    if errStream then
      local errReader = BufferedReader(InputStreamReader(errStream, "UTF-8"))
      local sb = StringBuilder()
      local l = errReader.readLine()
      while l ~= nil do
        sb.append(l)
        l = errReader.readLine()
      end
      errReader.close()
      errMsg = sb.toString()
    end
    conn.disconnect()
    return code, "", errMsg
  end

  local reader = BufferedReader(InputStreamReader(conn.getInputStream(), "UTF-8"))
  local fullText = StringBuilder()
  local totalChars = 0
  local lastNotifyTime = 0

  local okRead, readErr = pcall(function()
    local line = reader.readLine()
    while line ~= nil do
      if line:sub(1, 6) == "data: " then
        local jsonStr = line:sub(7)
        local parseOk, chunkText = pcall(function()
          local jsonResp = JSONObject(jsonStr)
          local candidates = jsonResp.getJSONArray("candidates")
          local firstCand = candidates.getJSONObject(0)
          local content = firstCand.getJSONObject("content")
          local parts = content.getJSONArray("parts")
          return parts.getJSONObject(0).getString("text")
        end)
        if parseOk and chunkText and chunkText ~= "" then
          local f = io.open(saveFilePath, "a")
          if f then
            f:write(chunkText)
            f:close()
          end
          fullText.append(chunkText)
          totalChars = totalChars + #chunkText
          local now = os.time()
          if onProgress and (now - lastNotifyTime >= 2) then
            lastNotifyTime = now
            onProgress(totalChars)
          end
        end
      end
      line = reader.readLine()
    end
  end)

  pcall(function() reader.close() end)
  pcall(function() conn.disconnect() end)

  if not okRead then
    return code, fullText.toString(), tostring(readErr)
  end
  return code, fullText.toString(), nil
end

local function parsePages(rawText)
  local pages = {}
  local delimiter = "===PAGE_BREAK==="
  local startIdx = 1
  while true do
    local foundStart, foundEnd = rawText:find(delimiter, startIdx, true)
    if not foundStart then
      local chunk = rawText:sub(startIdx):match("^%s*(.-)%s*$")
      if chunk ~= "" then
        table.insert(pages, chunk)
      end
      break
    end
    local chunk = rawText:sub(startIdx, foundStart - 1):match("^%s*(.-)%s*$")
    if chunk ~= "" then
      table.insert(pages, chunk)
    end
    startIdx = foundEnd + 1
  end
  if #pages == 0 then
    table.insert(pages, rawText)
  end
  return pages
end

local function showPdfResultDialog(pages, pdfTitle)
  local currentPage = 1
  local totalPages = #pages

  local resDlg = LuaDialog(context)
  resDlg.setTitle("Result: " .. tostring(pdfTitle))

  local pageIndicator = TextView(context)
  pageIndicator.setText("Page 1 of " .. tostring(totalPages))
  pageIndicator.setTextSize(16)
  pageIndicator.setPadding(0, 0, 0, 20)

  local contentText = TextView(context)
  contentText.setText(pages[1])
  contentText.setTextSize(16)
  contentText.setTextIsSelectable(true)
  contentText.setPadding(10, 10, 10, 10)

  local scroll = ScrollView(context)
  local scrollParams = LinearLayout.LayoutParams(
    ViewGroup.LayoutParams.MATCH_PARENT,
    650
  )
  scroll.setLayoutParams(scrollParams)
  scroll.addView(contentText)

  local prevBtn = Button(context)
  prevBtn.setText("Previous Page")
  prevBtn.setTextSize(15)
  prevBtn.setEnabled(false)

  local nextBtn = Button(context)
  nextBtn.setText("Next Page")
  nextBtn.setTextSize(15)
  nextBtn.setEnabled(totalPages > 1)

  local function updatePageUI()
    pageIndicator.setText("Page " .. tostring(currentPage) .. " of " .. tostring(totalPages))
    contentText.setText(pages[currentPage])
    scroll.scrollTo(0, 0)
    prevBtn.setEnabled(currentPage > 1)
    nextBtn.setEnabled(currentPage < totalPages)
  end

  prevBtn.setOnClickListener(View.OnClickListener{
    onClick = function()
      if currentPage > 1 then
        currentPage = currentPage - 1
        updatePageUI()
      end
    end
  })

  nextBtn.setOnClickListener(View.OnClickListener{
    onClick = function()
      if currentPage < totalPages then
        currentPage = currentPage + 1
        updatePageUI()
      end
    end
  })

  local copyBtn = Button(context)
  copyBtn.setText("Copy Page Text")
  copyBtn.setTextSize(15)
  copyBtn.setOnClickListener(View.OnClickListener{
    onClick = function()
      local cm = context.getSystemService(Context.CLIPBOARD_SERVICE)
      local clip = ClipData.newPlainText("PDF Page", pages[currentPage])
      cm.setPrimaryClip(clip)
      showToast("Page " .. tostring(currentPage) .. " copied!")
    end
  })

  local closeResBtn = Button(context)
  closeResBtn.setText("Close")
  closeResBtn.setTextSize(15)
  closeResBtn.setOnClickListener(View.OnClickListener{
    onClick = function()
      resDlg.dismiss()
    end
  })

  local navRow = LinearLayout(context)
  navRow.setOrientation(LinearLayout.HORIZONTAL)
  navRow.setPadding(0, 20, 0, 10)
  local btnParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1.0)
  prevBtn.setLayoutParams(btnParams)
  nextBtn.setLayoutParams(btnParams)
  navRow.addView(prevBtn)
  navRow.addView(nextBtn)

  local rootBox = LinearLayout(context)
  rootBox.setOrientation(LinearLayout.VERTICAL)
  rootBox.setPadding(45, 30, 45, 30)
  rootBox.addView(pageIndicator)
  rootBox.addView(scroll)
  rootBox.addView(navRow)
  rootBox.addView(copyBtn)
  rootBox.addView(closeResBtn)

  resDlg.setView(rootBox)
  resDlg.show()
end

local function openPdfSettingsDialog()
  local setDlg = LuaDialog(context)
  setDlg.setTitle("Settings - PDF Reader")

  local setLayout = LinearLayout(context)
  setLayout.setOrientation(LinearLayout.VERTICAL)
  setLayout.setPadding(45, 30, 45, 30)

  local fullWidth = LinearLayout.LayoutParams(
    ViewGroup.LayoutParams.MATCH_PARENT,
    ViewGroup.LayoutParams.WRAP_CONTENT
  )

  local keyLabel = TextView(context)
  keyLabel.setText("Enter Gemini API Key:")
  keyLabel.setTextSize(15)
  keyLabel.setLayoutParams(fullWidth)

  local keyInput = EditText(context)
  keyInput.setHint("Paste your API key here...")
  keyInput.setContentDescription("Enter Gemini API Key")
  keyInput.setText(savedApiKey)
  keyInput.setSingleLine(true)
  keyInput.setTextSize(16)
  keyInput.setMinHeight(120)
  keyInput.setFocusable(true)
  keyInput.setFocusableInTouchMode(true)
  keyInput.setLayoutParams(fullWidth)

  local modelLabel = TextView(context)
  modelLabel.setText("Select Gemini Model:")
  modelLabel.setTextSize(15)
  modelLabel.setPadding(0, 25, 0, 5)
  modelLabel.setLayoutParams(fullWidth)

  local modelSpinner = Spinner(context)
  local adapter = ArrayAdapter(context, android.R.layout.simple_spinner_dropdown_item, modelsList)
  modelSpinner.setAdapter(adapter)
  modelSpinner.setLayoutParams(fullWidth)

  for i, m in ipairs(modelsList) do
    if m == savedModel then
      modelSpinner.setSelection(i - 1)
      break
    end
  end

  local testBtn = Button(context)
  testBtn.setText("Test API Key")
  testBtn.setTextSize(16)
  testBtn.setLayoutParams(fullWidth)

  local saveBtn = Button(context)
  saveBtn.setText("Save API Key")
  saveBtn.setTextSize(16)
  saveBtn.setLayoutParams(fullWidth)

  local backBtn = Button(context)
  backBtn.setText("Go Back")
  backBtn.setTextSize(16)
  backBtn.setLayoutParams(fullWidth)

  testBtn.setOnClickListener(View.OnClickListener{
    onClick = function()
      local currentKey = tostring(keyInput.getText()):match("^%s*(.-)%s*$")
      local chosenModel = tostring(modelSpinner.getSelectedItem())
      if currentKey == "" then
        testBtn.setText("False (Empty Key)")
        return
      end
      testBtn.setText("Testing...")
      testBtn.setEnabled(false)

      Thread(Runnable{
        run = function()
          local testUrl = "https://generativelanguage.googleapis.com/v1beta/models/" .. chosenModel .. ":generateContent?key=" .. currentKey
          local payload = '{"contents":[{"parts":[{"text":"Reply with OK"}]}]}'
          local ok, code, resp = pcall(postJsonRequest, testUrl, payload)
          runOnUI(function()
            testBtn.setEnabled(true)
            if ok and code == 200 then
              testBtn.setText("Success")
            else
              testBtn.setText("False")
            end
          end)
        end
      }).start()
    end
  })

  saveBtn.setOnClickListener(View.OnClickListener{
    onClick = function()
      local currentKey = tostring(keyInput.getText()):match("^%s*(.-)%s*$")
      local chosenModel = tostring(modelSpinner.getSelectedItem())
      savedApiKey = currentKey
      savedModel = chosenModel
      local editor = pdfPrefs.edit()
      editor.putString("api_key", savedApiKey)
      editor.putString("model", savedModel)
      editor.commit()
      showToast("API Key & Model (" .. savedModel .. ") Saved!")
    end
  })

  backBtn.setOnClickListener(View.OnClickListener{
    onClick = function()
      setDlg.dismiss()
    end
  })

  setLayout.addView(keyLabel)
  setLayout.addView(keyInput)
  setLayout.addView(modelLabel)
  setLayout.addView(modelSpinner)

  local spacer = TextView(context)
  spacer.setHeight(25)
  setLayout.addView(spacer)

  setLayout.addView(testBtn)
  setLayout.addView(saveBtn)
  setLayout.addView(backBtn)

  local scrollWrap = ScrollView(context)
  scrollWrap.addView(setLayout)

  setDlg.setView(scrollWrap)
  setDlg.show()
end

local function openPdfPickerDialog(chooseBtnRef)
  local pdfs = scanAllPdfs()
  if #pdfs == 0 then
    showToast("No PDF files found in internal storage.")
    return
  end

  local names = {}
  for i, item in ipairs(pdfs) do
    table.insert(names, item.name)
  end

  local pickerDlg = LuaDialog(context)
  pickerDlg.setTitle("Select PDF (" .. tostring(#pdfs) .. " found)")

  local listView = ListView(context)
  local listAdapter = ArrayAdapter(context, android.R.layout.simple_list_item_1, names)
  listView.setAdapter(listAdapter)

  listView.setOnItemClickListener(AdapterView.OnItemClickListener{
    onItemClick = function(parent, view, position, id)
      local chosen = pdfs[position + 1]
      if chosen then
        selectedPdfPath = chosen.path
        selectedPdfName = chosen.name
        chooseBtnRef.setText("Choose PDF (" .. selectedPdfName .. ")")
        showToast("Selected: " .. selectedPdfName)
      end
      pickerDlg.dismiss()
    end
  })

  pickerDlg.setView(listView)
  pickerDlg.show()
end

local function openLanguagePickerDialog(langBtnRef)
  local langDlg = LuaDialog(context)
  langDlg.setTitle("Choose Translation Language")

  local listView = ListView(context)
  local langAdapter = ArrayAdapter(context, android.R.layout.simple_list_item_1, languagesList)
  listView.setAdapter(langAdapter)

  listView.setOnItemClickListener(AdapterView.OnItemClickListener{
    onItemClick = function(parent, view, position, id)
      local chosenLang = languagesList[position + 1]
      if chosenLang then
        selectedLanguage = chosenLang
        langBtnRef.setText("Choose Translation Language (" .. selectedLanguage .. ")")
        showToast("Language: " .. selectedLanguage)
      end
      langDlg.dismiss()
    end
  })

  langDlg.setView(listView)
  langDlg.show()
end

function open_pdf_extractor()
  local pdfDlg = LuaDialog(context)
  pdfDlg.setTitle("PDF to Text")

  local pdfLayout = LinearLayout(context)
  pdfLayout.setOrientation(LinearLayout.VERTICAL)
  pdfLayout.setPadding(45, 30, 45, 30)

  local btnChoosePdf = Button(context)
  btnChoosePdf.setText(selectedPdfName and ("Choose PDF (" .. selectedPdfName .. ")") or "Choose PDF")
  btnChoosePdf.setTextSize(16)
  btnChoosePdf.setOnClickListener(View.OnClickListener{
    onClick = function(v)
      openPdfPickerDialog(v)
    end
  })

  local btnChooseLang = Button(context)
  btnChooseLang.setText("Choose Translation Language (" .. selectedLanguage .. ")")
  btnChooseLang.setTextSize(16)
  btnChooseLang.setOnClickListener(View.OnClickListener{
    onClick = function(v)
      openLanguagePickerDialog(v)
    end
  })

  local btnProcess = Button(context)
  btnProcess.setText("Process")
  btnProcess.setTextSize(16)
  btnProcess.setOnClickListener(View.OnClickListener{
    onClick = function(v)
      if isProcessingPdf then return end
      if not selectedPdfPath then
        showToast("Please choose a PDF file first!")
        return
      end
      if savedApiKey == "" then
        showToast("Please enter and save your API Key in Settings first!")
        return
      end

      local cleanBookName = selectedPdfName:gsub("%.[pP][dD][fF]$", "")
      local txtFileName = cleanBookName .. ".txt"
      local saveFilePath = basePath .. txtFileName

      isProcessingPdf = true
      v.setText("Scanning & Saving to " .. txtFileName .. "...")
      v.setEnabled(false)
      showToast("Live saving started: " .. txtFileName)

      Thread(Runnable{
        run = function()
          local instructionText
          if selectedLanguage == "Default Language" then
            instructionText = "Extract all text from this PDF accurately page by page in its original language. Separate each page strictly with the exact delimiter ===PAGE_BREAK=== on its own line. Do not add extra commentary."
          else
            instructionText = "Extract all text from this PDF page by page and translate every page accurately into " .. selectedLanguage .. ". Separate each translated page strictly with the exact delimiter ===PAGE_BREAK=== on its own line. Do not add extra commentary."
          end

          local endpoint = "https://generativelanguage.googleapis.com/v1beta/models/" .. savedModel .. ":streamGenerateContent?alt=sse&key=" .. savedApiKey
          local ok, code, extractedText, streamErr = pcall(streamPdfAndSave, endpoint, selectedPdfPath, instructionText, saveFilePath, function(charsCount)
            runOnUI(function()
              v.setText("Saving... (" .. tostring(charsCount) .. " chars saved)")
            end)
          end)

          runOnUI(function()
            isProcessingPdf = false
            v.setText("Process")
            v.setEnabled(true)

            if not ok then
              showToast("Network Error: " .. tostring(code))
              return
            end

            if extractedText and extractedText ~= "" then
              if streamErr then
                showToast("Connection interrupted! Scanned part saved in Library: " .. txtFileName)
              else
                showToast("Completed! Saved in Library: " .. txtFileName)
              end
              local pages = parsePages(extractedText)
              showPdfResultDialog(pages, selectedPdfName)
            else
              if code == 0 and streamErr then
                showToast("Error: " .. tostring(streamErr))
              elseif code ~= 200 then
                showToast("API Error (" .. tostring(code) .. "). Check API Key or Model.")
              else
                showToast("Failed to read response from model.")
              end
            end
          end)
        end
      }).start()
    end
  })

  local btnPdfSettings = Button(context)
  btnPdfSettings.setText("PDF Settings (API Key & Model)")
  btnPdfSettings.setTextSize(16)
  btnPdfSettings.setOnClickListener(View.OnClickListener{
    onClick = function()
      openPdfSettingsDialog()
    end
  })

  local btnBackMain = Button(context)
  btnBackMain.setText("Back to Main Menu")
  btnBackMain.setTextSize(16)
  btnBackMain.setOnClickListener(View.OnClickListener{
    onClick = function()
      pdfDlg.dismiss()
      main_menu()
    end
  })

  pdfLayout.addView(btnChoosePdf)
  pdfLayout.addView(btnChooseLang)
  pdfLayout.addView(btnProcess)
  pdfLayout.addView(btnPdfSettings)
  pdfLayout.addView(btnBackMain)

  pdfDlg.setView(pdfLayout)
  pdfDlg.show()
end
function open_reader(title, content)
  local pages = {}
  
  local currentChunk = ""
  local hasSmartPaging = false

  for line in content:gmatch("[^\r\n]+") do
    local lower_line = string.lower(line)
    if lower_line:match("^%s*page number %d+%s*$") or 
       lower_line:match("^%s*page %d+%s*$") or 
       line:match("^%s*صفحہ %d+%s*$") then
       hasSmartPaging = true
       break
    end
  end

  if hasSmartPaging then
    for line in content:gmatch("[^\r\n]+") do
      local lower_line = string.lower(line)
      local isNewPage = lower_line:match("^%s*page number %d+%s*$") or 
                        lower_line:match("^%s*page %d+%s*$") or 
                        line:match("^%s*صفحہ %d+%s*$")
      
      if isNewPage then
        if currentChunk:gsub("%s", "") ~= "" then
          table.insert(pages, currentChunk)
        end
        currentChunk = line .. "\n"
      else
        currentChunk = currentChunk .. line .. "\n"
      end
    end
    if currentChunk:gsub("%s", "") ~= "" then table.insert(pages, currentChunk) end
  else
    for line in content:gmatch("[^\r\n]+") do
      if #currentChunk + #line > charLimit then
        table.insert(pages, currentChunk)
        currentChunk = line .. "\n"
      else
        currentChunk = currentChunk .. line .. "\n"
      end
    end
    if currentChunk ~= "" then table.insert(pages, currentChunk) end
  end
  
  if #pages == 0 then table.insert(pages, "No Content") end
  local currentPage = 1
  tempResumePos = 0
  if saved_remember_page == "true" and globalPositions[title] then
    local savedPage = globalPositions[title].page or 1
    if savedPage >= 1 and savedPage <= #pages then
      currentPage = savedPage
    end
    tempResumePos = globalPositions[title].pos or 0
  end
  lastReadPos = 0
  local isPlaying = false

  local layout = LinearLayout(service).setOrientation(1)
  local pageInfo = TextView(service).setText("Page " .. currentPage .. " of " .. #pages).setGravity(Gravity.CENTER).setPadding(0,10,0,20).setTextSize(20)
  layout.addView(pageInfo)

  local txtView = TextView(service).setText(pages[currentPage]).setPadding(30,30,30,30).setTextSize(18)
  local scroll = ScrollView(service); scroll.addView(txtView)
  layout.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1))

  local btnLayout = LinearLayout(service).setOrientation(1)
  local row1 = LinearLayout(service)
  local btnSearchPage = Button(service).setText("Search Page")
  local btnRewind = Button(service).setText("10s Backward")
  local btnForward = Button(service).setText("10s Forward")
  row1.addView(btnRewind, LinearLayout.LayoutParams(-1, -2, 1))
  row1.addView(btnSearchPage, LinearLayout.LayoutParams(-1, -2, 1.2))
  row1.addView(btnForward, LinearLayout.LayoutParams(-1, -2, 1))
  btnLayout.addView(row1)

  local row2 = LinearLayout(service)
  local btnPlay = Button(service).setText("Play")
  local btnStop = Button(service).setText("Stop")
  row2.addView(btnPlay, LinearLayout.LayoutParams(-1, -2, 1))
  row2.addView(btnStop, LinearLayout.LayoutParams(-1, -2, 1))
  btnLayout.addView(row2)

  local row3 = LinearLayout(service)
  local btnPrev = Button(service).setText("Previous Page")
  local btnNext = Button(service).setText("Next Page")
  row3.addView(btnPrev, LinearLayout.LayoutParams(-1, -2, 1))
  row3.addView(btnNext, LinearLayout.LayoutParams(-1, -2, 1))
  btnLayout.addView(row3)

  local btnBack = Button(service).setText("Back to Library")
  btnLayout.addView(btnBack)
  layout.addView(btnLayout)

  local readerDlg = LuaDialog(service).setTitle(title).setView(layout).show()

  playNextPage = function()
    if currentPage < #pages then
      service.handler.post(function()
        play_page_turn_sound()
        currentPage = currentPage + 1
        pageInfo.setText("Page " .. currentPage .. " of " .. #pages)
        txtView.setText(pages[currentPage])
        tempResumePos = 0
        lastReadPos = 0
        save_position(title, currentPage, 0)
        isPlaying = true
        btnPlay.setText("Pause")
        tts_speak(pages[currentPage])
      end)
    else
      service.handler.post(function()
        isPlaying = false
        btnPlay.setText("Play")
      end)
    end
  end

  local function update_page(index)
    if index >= 1 and index <= #pages then
      if tts_obj then tts_obj.stop() end
      play_page_turn_sound()
      currentPage = index
      pageInfo.setText("Page " .. currentPage .. " of " .. #pages)
      txtView.setText(pages[currentPage])
      tempResumePos = 0
      lastReadPos = 0
      save_position(title, currentPage, 0)
      local textToRead = pages[currentPage]
      isPlaying = true
      btnPlay.setText("Pause")
      tts_speak(textToRead)
    end
  end

  btnSearchPage.onClick = function()
    local edit = EditText(service).setHint("Enter page number...").setInputType(InputType.TYPE_CLASS_NUMBER)
    LuaDialog(service).setTitle("Search Page").setView(edit).setPositiveButton("Go", function()
      local target = tonumber(edit.getText().toString())
      if target and target >= 1 and target <= #pages then
        update_page(target)
      else
        print("Invalid page number")
      end
    end).show()
  end

  btnPlay.onClick = function()
    if not isPlaying then
      local textToRead = pages[currentPage]:sub(tempResumePos + 1)
      isPlaying = true
      btnPlay.setText("Pause")
      tts_speak(textToRead)
    else
      if tts_obj then 
        tts_obj.stop()
        tempResumePos = tempResumePos + lastReadPos
        lastReadPos = 0
        save_position(title, currentPage, tempResumePos)
      end
      isPlaying = false
      btnPlay.setText("Play")
    end
  end

  btnStop.onClick = function()
    if tts_obj then tts_obj.stop() end
    tempResumePos = 0
    lastReadPos = 0
    isPlaying = false
    btnPlay.setText("Play")
    save_position(title, currentPage, 0)
  end

  btnForward.onClick = function()
    if tts_obj then tts_obj.stop() end
    tempResumePos = tempResumePos + lastReadPos + 200
    lastReadPos = 0
    if tempResumePos >= #pages[currentPage] then
      if currentPage < #pages then
        update_page(currentPage + 1)
      else
        isPlaying = false
        btnPlay.setText("Play")
        print("End of Note")
      end
    else
      save_position(title, currentPage, tempResumePos)
      isPlaying = true
      btnPlay.setText("Pause")
      tts_speak(pages[currentPage]:sub(tempResumePos + 1))
    end
  end

  btnRewind.onClick = function()
    if tts_obj then tts_obj.stop() end
    tempResumePos = (tempResumePos + lastReadPos) - 200
    lastReadPos = 0
    if tempResumePos < 0 then
      if currentPage > 1 then
        update_page(currentPage - 1)
      else
        tempResumePos = 0
        save_position(title, currentPage, 0)
        isPlaying = true
        btnPlay.setText("Pause")
        tts_speak(pages[currentPage])
      end
    else
      save_position(title, currentPage, tempResumePos)
      isPlaying = true
      btnPlay.setText("Pause")
      tts_speak(pages[currentPage]:sub(tempResumePos + 1))
    end
  end

  btnNext.onClick = function() if currentPage < #pages then update_page(currentPage + 1) end end
  btnPrev.onClick = function() if currentPage > 1 then update_page(currentPage - 1) end end
  btnBack.onClick = function() 
    if tts_obj then tts_obj.stop() end
    isPlaying = false
    tempResumePos = tempResumePos + lastReadPos
    save_position(title, currentPage, tempResumePos)
    readerDlg.dismiss()
    show_saved_notes(currentPath) 
  end
end

function main_menu()
  local items = {"New Note", "New Folder", "Library", "PDF to Text", "Settings", "About", "Exit"}
  local lv = ListView(service)
  lv.adapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, items)
  local dlg = LuaDialog(service).setTitle("Notes Manager v1.0").setView(lv).show()
  lv.onItemClick = function(l, v, p, i)
    dlg.dismiss()
    if i == 0 then create_note_dialog() 
    elseif i == 1 then create_folder_dialog()
    elseif i == 2 then show_saved_notes(basePath) 
    elseif i == 3 then open_pdf_extractor()
    elseif i == 4 then show_settings()
    elseif i == 5 then show_about_info()
    elseif i == 6 then service.stop()
    end
  end
end

function show_saved_notes(path, filter)
  currentPath = path
  local files = File(path).list()
  local items = {"[ Back to Main Menu ]", "[ Search Notes ]"}
  if tostring(path) ~= basePath then table.insert(items, ".. Back to Previous Folder") end
  if files then 
    for i=0, #files-1 do 
      local fname = files[i]
      if fname ~= "config.dat" and fname ~= "positions.dat" then
        if not filter or fname:lower():find(filter:lower()) then 
          table.insert(items, fname) 
        end 
      end
    end 
  end
  local lv = ListView(service); lv.adapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, items)
  local dlg = LuaDialog(service).setTitle("Library").setView(lv).show()
  
  lv.onItemClick = function(l, v, p, i)
    local selected = items[i+1]
    if selected == "[ Back to Main Menu ]" then dlg.dismiss(); main_menu()
    elseif selected == "[ Search Notes ]" then
      dlg.dismiss()
      local se = EditText(service).setHint("Search...")
      LuaDialog(service).setTitle("Search").setView(se).setPositiveButton("Find", function() show_saved_notes(path, tostring(se.getText())) end).show()
    elseif selected == ".. Back to Previous Folder" then dlg.dismiss(); show_saved_notes(File(path).getParent() .. "/")
    elseif File(path .. selected).isDirectory() then dlg.dismiss(); show_saved_notes(path .. selected .. "/")
    else 
      dlg.dismiss()
      local f = io.open(currentPath .. selected, "r")
      local content = f and f:read("*a") or ""
      if f then f:close() end
      open_reader(selected, content)
    end
  end

  lv.onItemLongClick = function(l, v, p, i)
    local selected = items[i+1]
    if selected ~= "[ Back to Main Menu ]" and selected ~= "[ Search Notes ]" and selected ~= ".. Back to Previous Folder" then
      dlg.dismiss()
      show_note_options(selected)
      return true
    end
    return false
  end
end

function save_config_only()
  local f = io.open(configPath, "w")
  if f then
    f:write((saved_engine or "Default") .. "\n" .. (saved_lang or "Default") .. "\n" .. (saved_voice or "Default") .. "\n" .. (saved_speed or "1.0") .. "\n" .. (saved_remember_page or "true"))
    f:close()
  end
end

function show_settings()
  local layout = LinearLayout(service).setOrientation(1)
  local cbRemember = CheckBox(service).setText("Remember Last Page").setChecked(saved_remember_page == "true").setPadding(30, 20, 30, 20)
  cbRemember.setOnCheckedChangeListener(CompoundButton.OnCheckedChangeListener{
    onCheckedChanged = function(buttonView, isChecked)
      saved_remember_page = isChecked and "true" or "false"
      save_config_only()
    end
  })
  layout.addView(cbRemember)

  local items = {"Engine: "..(saved_engine or "Default"), "Language: "..(saved_lang or "Default"), "Voice: "..(saved_voice or "Default"), "Speed: "..(saved_speed or "1.0"), "Back to Main"}
  local lv = ListView(service); lv.adapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, items)
  layout.addView(lv)

  local dlg = LuaDialog(service).setTitle("Settings").setView(layout).show()
  lv.onItemClick = function(l, v, p, i)
    dlg.dismiss()
    if i == 0 then
      local engines = tts_obj.getEngines()
      local names, labels = {}, {}
      for k=0, engines.size()-1 do table.insert(names, engines.get(k).name); table.insert(labels, engines.get(k).label) end
      table.insert(labels, "[ Back ]")
      local elv = ListView(service); elv.adapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, labels)
      local edlg = LuaDialog(service).setTitle("Engines").setView(elv).show()
      elv.onItemClick = function(l2,v2,p2,i2) 
        edlg.dismiss()
        if labels[i2+1] ~= "[ Back ]" then saved_engine = names[i2+1]; save_and_reload() else show_settings() end
      end
    elseif i == 1 then
      local langs = {"Urdu (ur_PK)", "Urdu (ur_IN)", "English (en_US)", "Hindi (hi_IN)", "Arabic (ar_SA)", "Bengali (bn_BD)", "Chinese (zh_CN)", "Default", "[ Back ]"}
      local llv = ListView(service); llv.adapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, langs)
      local ldlg = LuaDialog(service).setTitle("Select Language").setView(llv).show()
      llv.onItemClick = function(l3,v3,p3,i3) 
        ldlg.dismiss()
        if langs[i3+1] ~= "[ Back ]" then saved_lang = langs[i3+1]; save_and_reload() else show_settings() end
      end
    elseif i == 2 then
      local voices = tts_obj.getVoices()
      local v_names = {}
      if voices and voices.size() > 0 then
        local selected_lang_code = saved_lang:match("%((.-)%)") or ""
        local it = voices.iterator()
        while it.hasNext() do 
          local v = it.next()
          if selected_lang_code == "" or tostring(v.getLocale()):find(selected_lang_code) then table.insert(v_names, v.getName()) end
        end
      end
      table.insert(v_names, "[ Back ]")
      local vlv = ListView(service); vlv.adapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, v_names)
      local vdlg = LuaDialog(service).setTitle("Select Voice").setView(vlv).show()
      vlv.onItemClick = function(l4,v4,p4,i4) 
        vdlg.dismiss()
        if v_names[i4+1] ~= "[ Back ]" then saved_voice = v_names[i4+1]; save_and_reload() else show_settings() end
      end
    elseif i == 3 then
      local speeds = {"0.5", "0.8", "1.0", "1.2", "1.5", "2.0", "[ Back ]"}
      local slv = ListView(service); slv.adapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, speeds)
      local sdlg = LuaDialog(service).setTitle("Speech Speed").setView(slv).show()
      slv.onItemClick = function(l5,v5,p5,i5) 
        sdlg.dismiss()
        if speeds[i5+1] ~= "[ Back ]" then saved_speed = speeds[i5+1]; save_and_reload() else show_settings() end
      end
    elseif i == 4 then main_menu() end
  end
end

function save_and_reload()
  save_config_only()
  init_tts(saved_engine)
  show_settings()
end

function show_note_options(fileName)
  local options = {"Copy", "Edit", "Share", "Delete", "Rename", "Back"}
  local lv = ListView(service); lv.adapter = ArrayAdapter(service, android.R.layout.simple_list_item_1, options)
  local dlg = LuaDialog(service).setTitle(fileName).setView(lv).show()
  lv.onItemClick = function(l, v, p, i)
    dlg.dismiss()
    local isDir = File(currentPath .. fileName).isDirectory()
    local content = ""
    if not isDir then
      local f = io.open(currentPath .. fileName, "r")
      if f then content = f:read("*a"); f:close() end
    else
      content = fileName
    end
    
    if i == 0 then 
      import "android.content.Context"
      import "android.content.ClipData"
      local textToCopy = content
      if #textToCopy > 100000 then
        textToCopy = string.sub(textToCopy, 1, 100000)
        print("کتاب بڑی ہے، صرف ابتدائی حصہ کاپی ہوا۔ مکمل شیئر کریں۔")
      else
        print("Copied")
      end
      pcall(function()
        local clipboard = service.getSystemService(Context.CLIPBOARD_SERVICE)
        local clip = ClipData.newPlainText("Copied Note", textToCopy)
        clipboard.setPrimaryClip(clip)
      end)
    elseif i == 1 then 
      if isDir then rename_dialog(fileName) else create_note_dialog(fileName:gsub("%.txt$", ""), content) end
    elseif i == 2 then
      local intent = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, content)
      service.startActivity(Intent.createChooser(intent, "Share"))
    elseif i == 3 then 
      LuaDialog(service).setTitle("Warning")
      .setMessage("Are you sure you want to delete this? This action cannot be undone.")
      .setPositiveButton("Yes, Delete", function()
        if isDir then
          local function deleteDir(f)
            if f.isDirectory() then
              local files = f.listFiles()
              if files then for k=0, #files-1 do deleteDir(files[k]) end end
            end
            f.delete()
          end
          deleteDir(File(currentPath .. fileName))
        else
          File(currentPath .. fileName).delete()
        end
        print("Deleted successfully")
        show_saved_notes(currentPath)
      end)
      .setNegativeButton("Cancel", function() show_saved_notes(currentPath) end).show()
    elseif i == 4 then rename_dialog(fileName)
    elseif i == 5 then show_saved_notes(currentPath) end
  end
end

function create_note_dialog(n, c)
  local layout = LinearLayout(service).setOrientation(1)
  local eN = EditText(service).setHint("Title").setText(n or "")
  local eC = EditText(service).setHint("Content").setText(c or "")
  layout.addView(eN); layout.addView(eC)
  LuaDialog(service).setTitle("Editor").setView(layout).setPositiveButton("Save", function()
    local f = io.open(currentPath .. tostring(eN.getText()) .. ".txt", "w")
    f:write(tostring(eC.getText())):close()
    show_saved_notes(currentPath)
  end).setNegativeButton("Back", function() show_saved_notes(currentPath) end).show()
end

function rename_dialog(old)
  local isDir = File(currentPath .. old).isDirectory()
  local defaultText = isDir and old or old:gsub("%.txt$", "")
  local edit = EditText(service).setText(defaultText)
  LuaDialog(service).setTitle("Rename").setView(edit).setPositiveButton("OK", function()
    local newName = tostring(edit.getText())
    if not isDir and not newName:find("%.txt$") then newName = newName .. ".txt" end
    File(currentPath .. old).renameTo(File(currentPath .. newName))
    show_saved_notes(currentPath)
  end).setNegativeButton("Back", nil).show()
end

function create_folder_dialog()
  local e = EditText(service).setHint("Folder Name")
  LuaDialog(service).setTitle("New Folder").setView(e).setPositiveButton("Create", function()
    File(currentPath .. tostring(e.getText())).mkdirs(); show_saved_notes(currentPath)
  end).setNegativeButton("Back", function() show_saved_notes(currentPath) end).show()
end

function show_about_info()
  local info = "Notes Manager Pro\n" ..
               "Developer: Hafiz Khair Din\n" ..
               "Version: 1.0\n\n" ..
               "Advanced Smart Page Break for Urdu Books"
  LuaDialog(service).setTitle("About").setMessage(info).setPositiveButton("OK", function() main_menu() end).show()
end

main_menu()

-- Start Update Check in Background (3 seconds after launch)
Thread(luajava.bindClass("java.lang.Runnable"){
    run = function()
        Thread.sleep(3000)
        checkUpdate()
    end
}).start()