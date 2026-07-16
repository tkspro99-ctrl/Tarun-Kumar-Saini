require "import"
import "android.content.Context"
import "android.hardware.SensorManager"
import "android.hardware.Sensor"
import "android.hardware.SensorEventListener"
import "android.hardware.camera2.CameraManager"
import "java.lang.reflect.Array"
import "android.telephony.TelephonyManager"
import "android.media.AudioManager"
import "android.media.MediaPlayer"
import "android.media.MediaRecorder"
import "android.media.RingtoneManager"
import "android.os.Handler"
import "android.os.Looper"
import "android.content.Intent"
import "android.net.Uri"
import "android.provider.MediaStore"
import "android.app.AlertDialog"
import "android.content.DialogInterface"
import "android.widget.LinearLayout"
import "android.widget.Button"
import "android.widget.ScrollView"
import "android.widget.TextView"
import "android.view.Gravity"
import "android.graphics.Color"

local currentVersion = 2.0 -- B.2 Version
local currentFilePath = ""
pcall(function() currentFilePath = debug.getinfo(1).source:match("@?(.*)") end)

local sensorManager = service.getSystemService(Context.SENSOR_SERVICE)
local audioManager = service.getSystemService(Context.AUDIO_SERVICE)
local activeListener = nil
local mediaRecorder = nil
local mediaPlayer = nil
local dialog = nil
local audioFilePath = service.getExternalFilesDir(nil).getAbsolutePath() .. "/mic_test.amr"

local function safeVibrate() 
    pcall(function() service.vibrate() end) 
end

local function stopAllSensors(isAutoSilent)
    local wasActive = false
    if activeListener then 
        sensorManager.unregisterListener(activeListener)
        activeListener = nil
        wasActive = true 
    end
    if mediaRecorder then 
        pcall(function() mediaRecorder.stop() mediaRecorder.release() end)
        mediaRecorder = nil
        wasActive = true 
    end
    if mediaPlayer then 
        pcall(function() mediaPlayer.stop() mediaPlayer.release() end)
        mediaPlayer = nil
        wasActive = true 
    end
    if not isAutoSilent then
        if wasActive then service.speak("Test stopped.") else service.speak("No test is running.") end
    end
end

-- ==================== UPDATE SYSTEM (TWO-FILE APPROACH) ====================
local function checkForUpdates(isSilent)
    -- यहाँ नया और एकदम साफ़ लिंक डाल दिया गया है
    local versionUrl = "https://raw.githubusercontent.com/tkspro99-ctrl/System-Analyzer/main/Version.txt"
    local codeUrl = "https://raw.githubusercontent.com/tkspro99-ctrl/System-Analyzer/main/main.lua"
    
    if not isSilent then service.speak("Checking for updates...") end
    
    -- Step 1: Check Version.txt
    task(function(vUrl)
        require "import"
        local URL = luajava.bindClass("java.net.URL")
        local Scanner = luajava.bindClass("java.util.Scanner")
        local success, vText = pcall(function()
            local conn = URL(vUrl).openConnection()
            conn.setConnectTimeout(6000)
            conn.setReadTimeout(6000)
            conn.setRequestProperty("User-Agent", "Mozilla/5.0")
            local is = conn.getInputStream()
            local scanner = Scanner(is).useDelimiter("\\A")
            local text = scanner.hasNext() and scanner.next() or ""
            is.close()
            return text
        end)
        if success and vText ~= "" then return vText else return "ERROR" end
    end, versionUrl, function(versionData)
        if versionData == "ERROR" then
            if not isSilent then service.speak("Update check failed. Check your internet connection.") end
            return
        end
        
        local remoteVersion = tonumber(versionData) or 0
        
        -- Step 2: Download main.lua (Fast download with BufferedReader and 15s timeout)
        if remoteVersion > currentVersion then
            if not isSilent then service.speak("New update available! Preparing...") end
            
            task(function(cUrl)
                require "import"
                local URL = luajava.bindClass("java.net.URL")
                local BufferedReader = luajava.bindClass("java.io.BufferedReader")
                local InputStreamReader = luajava.bindClass("java.io.InputStreamReader")
                local StringBuilder = luajava.bindClass("java.lang.StringBuilder")
                
                local success, cText = pcall(function()
                    local conn = URL(cUrl).openConnection()
                    conn.setConnectTimeout(15000)
                    conn.setReadTimeout(15000)
                    conn.setRequestProperty("User-Agent", "Mozilla/5.0")
                    
                    local is = conn.getInputStream()
                    local reader = BufferedReader(InputStreamReader(is))
                    local builder = StringBuilder()
                    local line = reader.readLine()
                    
                    while line do
                        builder.append(line).append("\n")
                        line = reader.readLine()
                    end
                    
                    reader.close()
                    return builder.toString()
                end)
                
                if success and cText and cText ~= "" then return cText else return "ERROR" end
            end, codeUrl, function(downloadedCode)
                if downloadedCode == "ERROR" then
                    service.speak("Failed to download the new code.")
                    return
                end
                
                local d = AlertDialog.Builder(service)
                d.setTitle("🚀 Update Available")
                d.setMessage("New version " .. remoteVersion .. " is ready. Update now?")
                d.setPositiveButton("Update", function()
                    local success = pcall(function()
                        local f = io.open(currentFilePath, "w+") 
                        f:write(downloadedCode) 
                        f:close()
                    end)
                    if success then service.speak("Tool updated successfully. Please restart it.")
                    else service.speak("Failed to save the update.") end
                end)
                d.setNegativeButton("Later", nil)
                local dlg = d.create()
                dlg.getWindow().setType(2032)
                dlg.show()
            end)
        else
            if not isSilent then service.speak("You are already using the latest version.") end
        end
    end)
end

-- ==================== SMART ACCESSIBILITY UI ====================
local function showInfo(title, infoList)
    local layout = LinearLayout(service)
    layout.setOrientation(LinearLayout.VERTICAL)
    layout.setPadding(25, 25, 25, 25)
    layout.setBackgroundColor(Color.WHITE)
    
    local scroll = ScrollView(service)
    local innerLayout = LinearLayout(service)
    innerLayout.setOrientation(LinearLayout.VERTICAL)
    
    for i, textData in ipairs(infoList) do
        local tv = TextView(service)
        tv.setText(textData)
        tv.setTextSize(17)
        tv.setTextColor(Color.BLACK)
        tv.setPadding(15, 15, 15, 15)
        tv.setFocusable(true)
        innerLayout.addView(tv)
    end
    
    scroll.addView(innerLayout)
    layout.addView(scroll)
    
    local d = AlertDialog.Builder(service)
    d.setTitle(title)
    d.setView(layout)
    d.setPositiveButton("Close", nil)
    local dlg = d.create()
    dlg.getWindow().setType(2032)
    dlg.show()
end

-- ==================== INSTRUCTIONS (STRICTLY ENGLISH WITH "HOW TO") ====================
local function showInstructions()
    local inst = {
        "--- HARDWARE SENSORS ---",
        "â€¢ Proximity Sensor: Bring your hand close to the top earpiece of the phone to test the screen-off sensor.",
        "â€¢ Light Sensor: Shine a light on the top of your screen or cover it to test the auto-brightness sensor.",
        "â€¢ Accelerometer: Tilt your phone left, right, up, and down to test device movement detection.",
        "â€¢ Gyroscope: Rotate your phone in the air to test rotation hardware.",
        "â€¢ EMF Radar: Move your phone near electronic devices. It will beep if radiation is above 80uT.",
        "â€¢ Camera Hardware: Click to automatically count and verify all working camera lenses on your device.",
        "â€¢ Fingerprint Sensor: Click to verify if the biometric hardware is active and responding.",
        "",
        "--- AUDIO & MIC ---",
        "â€¢ Standard Speaker: Click to play sound through all speakers simultaneously.",
        "â€¢ Dual Speaker: Listens closely as it tests the top and bottom speakers separately.",
        "â€¢ Microphone Test: Speak into the mic for 3 seconds after the beep, then listen to your recorded voice.",
        "",
        "--- SOFTWARE & NETWORK ---",
        "â€¢ Software Info: Click to view phone brand, model, Android version, and available free RAM.",
        "â€¢ CPU & Advanced System Check: Click to get a full report on CPU cores, storage, display, and root status.",
        "â€¢ SIM Network: Click to check your currently active SIM network operator.",
        "â€¢ Network Speed: Click to start a live download speed test (Results in Mbps).",
        "â€¢ Real-Time Speed: Click to monitor your phone's live internet data usage.",
        "",
        "--- BATTERY TOOLS ---",
        "â€¢ Deep Battery: Click to check actual battery health, temperature, voltage, and charging status.",
        "â€¢ Battery Draining Apps: Click to open system battery settings and find power-hungry applications."
    }
    showInfo("Instructions", inst)
end

-- ==================== ABOUT & ALL EXTRA INFO BUTTONS ====================
local function showAboutInfo()
    local layout = LinearLayout(service)
    layout.setOrientation(LinearLayout.VERTICAL)
    layout.setPadding(20, 20, 20, 20)
    
    local tv = TextView(service)
    tv.setText("System Analyzer B.2\nDeveloper: Tarun Kumar Saini")
    tv.setTextSize(18)
    tv.setPadding(0, 0, 0, 20)
    layout.addView(tv)
    
    local aboutDlg -- à¤¡à¤¿à¤•à¥à¤²à¥‡à¤¯à¤° à¤•à¤¿à¤¯à¤¾ à¤¤à¤¾à¤•à¤¿ à¤¬à¤Ÿà¤¨à¥‹à¤‚ à¤•à¥‡ à¤…à¤‚à¤¦à¤° à¤‡à¤¸à¥à¤¤à¥‡à¤®à¤¾à¤² à¤•à¤° à¤¸à¤•à¥‡à¤‚
    
    -- 1. Instructions
    local btnInst = Button(service) 
    btnInst.setText("Instructions") 
    btnInst.onClick = showInstructions 
    layout.addView(btnInst)

    -- 2. Check Update
    local btnUpdate = Button(service)
    btnUpdate.setText("Check Update")
    btnUpdate.onClick = function() checkForUpdates(false) end
    layout.addView(btnUpdate)
    
    -- 3. Send Feedback (à¤•à¥à¤²à¤¿à¤• à¤•à¤°à¤¤à¥‡ à¤¹à¥€ About à¤”à¤° Main à¤µà¤¿à¤‚à¤¡à¥‹ à¤¦à¥‹à¤¨à¥‹à¤‚ à¤•à¥à¤²à¥‹à¤œ à¤¹à¥‹ à¤œà¤¾à¤à¤‚à¤—à¥€)
    local btnFeedback = Button(service) 
    btnFeedback.setText("Send Feedback") 
    btnFeedback.onClick = function() 
        if aboutDlg then aboutDlg.dismiss() end
        if dialog then dialog.dismiss() end
        service.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/919354437157"))) 
    end
    layout.addView(btnFeedback)

    -- 4. Join WhatsApp Group (à¤•à¥à¤²à¤¿à¤• à¤•à¤°à¤¤à¥‡ à¤¹à¥€ About à¤”à¤° Main à¤µà¤¿à¤‚à¤¡à¥‹ à¤¦à¥‹à¤¨à¥‹à¤‚ à¤•à¥à¤²à¥‹à¤œ à¤¹à¥‹ à¤œà¤¾à¤à¤‚à¤—à¥€)
    local b1 = Button(service) 
    b1.setText("Join WhatsApp Group") 
    b1.onClick = function() 
        if aboutDlg then aboutDlg.dismiss() end
        if dialog then dialog.dismiss() end
        service.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://chat.whatsapp.com/Fs9aN5y9Yx3It4awzlVjVm"))) 
    end
    layout.addView(b1)
    
    -- 5. Join Telegram Group (à¤•à¥à¤²à¤¿à¤• à¤•à¤°à¤¤à¥‡ à¤¹à¥€ About à¤”à¤° Main à¤µà¤¿à¤‚à¤¡à¥‹ à¤¦à¥‹à¤¨à¥‹à¤‚ à¤•à¥à¤²à¥‹à¤œ à¤¹à¥‹ à¤œà¤¾à¤à¤‚à¤—à¥€)
    local btnTelegram = Button(service) 
    btnTelegram.setText("Join Telegram Group") 
    btnTelegram.onClick = function() 
        if aboutDlg then aboutDlg.dismiss() end
        if dialog then dialog.dismiss() end
        service.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://t.me/diamondtechvision"))) 
    end
    layout.addView(btnTelegram)
    
    -- 6. Visit YouTube Channel (à¤•à¥à¤²à¤¿à¤• à¤•à¤°à¤¤à¥‡ à¤¹à¥€ About à¤”à¤° Main à¤µà¤¿à¤‚à¤¡à¥‹ à¤¦à¥‹à¤¨à¥‹à¤‚ à¤•à¥à¤²à¥‹à¤œ à¤¹à¥‹ à¤œà¤¾à¤à¤‚à¤—à¥€)
    local b2 = Button(service) 
    b2.setText("Visit Diamond Tech Vision YouTube Channel") 
    b2.onClick = function() 
        if aboutDlg then aboutDlg.dismiss() end
        if dialog then dialog.dismiss() end
        service.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://www.youtube.com/@Diamond_Tech_Vision.99"))) 
    end
    layout.addView(b2)
    
    aboutDlg = AlertDialog.Builder(service).setTitle("About & Information").setView(layout).setPositiveButton("Close", nil).create()
    aboutDlg.getWindow().setType(2032)
    aboutDlg.show()
end

-- ==================== HARDWARE TESTS ====================
local function testCameraHardware()
    stopAllSensors(true)
    local cm = service.getSystemService(Context.CAMERA_SERVICE)
    if cm then
        local success, idList = pcall(function() return cm.getCameraIdList() end)
        if success and idList then
            local len = Array.getLength(idList)
            if len > 0 then service.speak("Total " .. tostring(len) .. " camera lenses found. Hardware OK.") safeVibrate()
            else service.speak("No camera lenses found.") end
        end
    end
end

local function testBiometricHardware()
    stopAllSensors(true)
    local success = pcall(function()
        local Build = luajava.bindClass("android.os.Build")
        if Build.VERSION.SDK_INT >= 29 then
            local bm = service.getSystemService("biometric")
            if bm then service.speak("Biometric sensor is active and OK.") safeVibrate() return end
        end
        local fm = service.getSystemService("fingerprint")
        if fm then
            if fm.isHardwareDetected() then service.speak("Fingerprint sensor is active and OK.") safeVibrate()
            else service.speak("Fingerprint hardware is faulty or missing.") end
        else service.speak("No biometric hardware found on this device.") end
    end)
    if not success then service.speak("Error testing biometric hardware.") end
end

local function testSpeakerChannel(mode)
    stopAllSensors(true)
    pcall(function() audioManager.setStreamVolume(AudioManager.STREAM_MUSIC, audioManager.getStreamMaxVolume(AudioManager.STREAM_MUSIC), 0) end)
    local systemAlertUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
    
    if mode == "all" then 
        service.speak("Both speakers playing.")
        pcall(function() mediaPlayer = MediaPlayer.create(service, systemAlertUri) mediaPlayer.start() end)
    else
        service.speak("Left Top Speaker.")
        pcall(function()
            mediaPlayer = MediaPlayer.create(service, systemAlertUri)
            mediaPlayer.setVolume(1.0, 0.0)
            mediaPlayer.start()
            Handler(Looper.getMainLooper()).postDelayed(function()
                pcall(function()
                    if mediaPlayer then mediaPlayer.stop() mediaPlayer.release() end
                    service.speak("Right Bottom Speaker.")
                    mediaPlayer = MediaPlayer.create(service, systemAlertUri)
                    mediaPlayer.setVolume(0.0, 1.0)
                    mediaPlayer.start()
                end)
            end, 2000)
        end)
    end
end

local function testMicrophoneHardware()
    stopAllSensors(true)
    service.speak("Speak for 3 seconds after beep...")
    safeVibrate()
    mediaRecorder = MediaRecorder()
    mediaRecorder.setAudioSource(MediaRecorder.AudioSource.MIC)
    mediaRecorder.setOutputFormat(MediaRecorder.OutputFormat.AMR_NB)
    mediaRecorder.setAudioEncoder(MediaRecorder.AudioEncoder.AMR_NB)
    mediaRecorder.setOutputFile(audioFilePath)
    pcall(function() mediaRecorder.prepare() mediaRecorder.start() end)
    
    Handler(Looper.getMainLooper()).postDelayed(function()
        if mediaRecorder then
            pcall(function() mediaRecorder.stop() mediaRecorder.release() end)
            mediaRecorder = nil
            service.speak("Playing your voice...")
            mediaPlayer = MediaPlayer()
            pcall(function() mediaPlayer.setDataSource(audioFilePath) mediaPlayer.prepare() mediaPlayer.start() end)
        end
    end, 3000)
end

-- ==================== SENSOR TESTS ====================
local lastState = ""
local function startSensorTest(sensorType, name)
    stopAllSensors(true)
    local sensor = sensorManager.getDefaultSensor(sensorType)
    if not sensor then service.speak(name .. " not available") return end
    
    lastState = ""
    local maxRange = sensor.getMaximumRange()
    
    activeListener = luajava.createProxy("android.hardware.SensorEventListener", {
        onSensorChanged = function(event)
            local currentState = ""
            if sensorType == Sensor.TYPE_PROXIMITY then
                if event.values[0] < maxRange then currentState = "Covered" else currentState = "Open" end
            elseif sensorType == Sensor.TYPE_LIGHT then
                local lux = event.values[0]
                if lux < 10 then currentState = "Dark" elseif lux < 200 then currentState = "Normal Light" else currentState = "Bright Light" end
            elseif sensorType == Sensor.TYPE_ACCELEROMETER then
                local x, y, z = event.values[0], event.values[1], event.values[2]
                if math.abs(x) > math.abs(y) and math.abs(x) > math.abs(z) then
                    currentState = (x > 5) and "Left Tilted" or "Right Tilted"
                elseif math.abs(y) > math.abs(x) and math.abs(y) > math.abs(z) then
                    currentState = (y > 5) and "Normal Standing" or "Upside Down"
                else
                    currentState = (z > 5) and "Screen Up" or "Screen Down"
                end
            elseif sensorType == Sensor.TYPE_MAGNETIC_FIELD then
                local x, y, z = event.values[0], event.values[1], event.values[2]
                local total = math.sqrt((x*x) + (y*y) + (z*z))
                currentState = (total > 100) and "Metal Detected!" or "Normal Field"
            elseif sensorType == Sensor.TYPE_GYROSCOPE then
                local x, y, z = event.values[0], event.values[1], event.values[2]
                currentState = (math.abs(x) > 2 or math.abs(y) > 2 or math.abs(z) > 2) and "Phone Rotating" or "Stationary"
            end
            
            if currentState ~= "" and currentState ~= lastState then
                lastState = currentState
                if currentState == "Covered" or currentState == "Metal Detected!" then 
                    safeVibrate() 
                    pcall(function()
                        local ToneGenerator = luajava.bindClass("android.media.ToneGenerator")
                        local AudioManager = luajava.bindClass("android.media.AudioManager")
                        local toneG = ToneGenerator(AudioManager.STREAM_MUSIC, 100)
                        toneG.startTone(ToneGenerator.TONE_PROP_BEEP, 150)
                        Handler(Looper.getMainLooper()).postDelayed(function() pcall(function() toneG.release() end) end, 200)
                    end)
                end 
                service.speak(currentState)
            end
        end,
        onAccuracyChanged = function(s, a) end
    })
    sensorManager.registerListener(activeListener, sensor, SensorManager.SENSOR_DELAY_NORMAL)
    service.speak(name .. " active.")
end

local function startEMFRadar()
    stopAllSensors(true)
    local sensor = sensorManager.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
    if not sensor then service.speak("EMF Radar not available.") return end

    local SystemClock = luajava.bindClass("android.os.SystemClock")
    local ToneGenerator = luajava.bindClass("android.media.ToneGenerator")
    local AudioManager = luajava.bindClass("android.media.AudioManager")
    local toneG = nil
    pcall(function() toneG = ToneGenerator(AudioManager.STREAM_MUSIC, 100) end)

    local tv = TextView(service)
    tv.setText("Starting Radar...")
    tv.setTextSize(22)
    tv.setGravity(Gravity.CENTER)
    tv.setTextColor(Color.parseColor("#008000"))
    tv.setPadding(40, 60, 40, 60)

    local layout = LinearLayout(service)
    layout.setOrientation(LinearLayout.VERTICAL)
    layout.setBackgroundColor(Color.WHITE)
    layout.addView(tv)

    local d = AlertDialog.Builder(service).setTitle("âš¡ EMF Radar Sensor").setView(layout).setPositiveButton("Close", nil).create()
    d.getWindow().setType(2032)

    local lastVibrateTime = 0

    activeListener = luajava.createProxy("android.hardware.SensorEventListener", {
        onSensorChanged = function(event)
            local total = math.sqrt(event.values[0]^2 + event.values[1]^2 + event.values[2]^2)
            tv.setText(string.format("Current EMF Level:\n%.2f ÂµT", total))

            if total > 80 then
                tv.setTextColor(Color.parseColor("#FF0000")) 
                local now = SystemClock.elapsedRealtime()
                local delay = math.max(50, 600 - ((total - 80) * 4)) 
                if (now - lastVibrateTime) > delay then
                    lastVibrateTime = now
                    safeVibrate()
                    if toneG then pcall(function() toneG.startTone(ToneGenerator.TONE_CDMA_PIP, 40) end) end
                end
            elseif total > 60 then
                tv.setTextColor(Color.parseColor("#FFA500")) 
            else
                tv.setTextColor(Color.parseColor("#008000")) 
            end
        end,
        onAccuracyChanged = function() end
    })

    sensorManager.registerListener(activeListener, sensor, SensorManager.SENSOR_DELAY_GAME)
    
    d.setOnDismissListener(luajava.createProxy("android.content.DialogInterface$OnDismissListener", {
        onDismiss = function()
            stopAllSensors(true)
            if toneG then pcall(function() toneG.release() end) end
            service.speak("EMF Radar closed.")
        end
    }))

    d.show()
    service.speak("EMF Radar activated.")
end

-- ==================== SYSTEM & NETWORK ====================
local function testSoftwareDetails()
    stopAllSensors(true)
    pcall(function()
        local Build = luajava.bindClass("android.os.Build")
        local ActivityManager = luajava.bindClass("android.app.ActivityManager")
        local memInfo = ActivityManager.MemoryInfo()
        service.getSystemService(Context.ACTIVITY_SERVICE).getMemoryInfo(memInfo)
        
        local infoList = {
            "1. Phone Brand: " .. tostring(Build.BRAND),
            "2. Phone Model: " .. tostring(Build.MODEL),
            "3. Android Version: " .. tostring(Build.VERSION.RELEASE),
            "4. Security Patch Date: " .. tostring(Build.VERSION.SECURITY_PATCH),
            "5. Available Free RAM: " .. math.floor(memInfo.availMem / 1048576) .. " MB"
        }
        showInfo("Software Details", infoList)
        service.speak("Showing software details.")
    end)
end

local function testAdvancedSystemInfo()
    stopAllSensors(true)
    local infoList = {}
    local Build = luajava.bindClass("android.os.Build")
    local SystemClock = luajava.bindClass("android.os.SystemClock")

    table.insert(infoList, "--- DEVICE IDENTITY ---")
    pcall(function()
        table.insert(infoList, "Manufacturer: " .. tostring(Build.MANUFACTURER))
        table.insert(infoList, "Device Code: " .. tostring(Build.DEVICE))
        table.insert(infoList, "Hardware Chip: " .. tostring(Build.HARDWARE))
        table.insert(infoList, "Android API Level: " .. tostring(Build.VERSION.SDK_INT))
    end)

    table.insert(infoList, "\n--- CPU & PROCESSING ---")
    pcall(function()
        local cores = "Unknown"
        local f = io.open("/sys/devices/system/cpu/possible", "r")
        if f then
            local val = f:read("*a")
            f:close()
            local maxCore = val:match("%d+%-(%d+)")
            if maxCore then cores = tostring(tonumber(maxCore) + 1) end
        end
        if cores == "Unknown" then cores = tostring(java.lang.Runtime.getRuntime().availableProcessors()) end
        table.insert(infoList, "Total CPU Cores: " .. cores .. " Cores")
        
        local arch = Build.CPU_ABI
        if not arch then arch = Build.SUPPORTED_ABIS[0] end
        table.insert(infoList, "CPU Architecture: " .. tostring(arch))
    end)

    pcall(function()
        local cpuFreq = "Unknown"
        local f_freq = io.open("/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq", "r")
        if f_freq then
            local freqVal = tonumber(f_freq:read("*l"))
            f_freq:close()
            if freqVal then cpuFreq = string.format("%.2f", freqVal / 1000000) .. " GHz" end
        end
        table.insert(infoList, "Max CPU Speed: " .. cpuFreq)
    end)

    table.insert(infoList, "\n--- STORAGE & MEMORY ---")
    pcall(function()
        local StatFs = luajava.bindClass("android.os.StatFs")
        local Environment = luajava.bindClass("android.os.Environment")
        local stat = StatFs(Environment.getDataDirectory().getPath())
        local blockSize = stat.getBlockSizeLong()
        local totalBlocks = stat.getBlockCountLong()
        local availableBlocks = stat.getAvailableBlocksLong()
        
        local totalStorageGB = math.floor((totalBlocks * blockSize) / (1024 * 1024 * 1024))
        local freeStorageGB = math.floor((availableBlocks * blockSize) / (1024 * 1024 * 1024))
        table.insert(infoList, "Total Internal Storage: ~" .. tostring(totalStorageGB) .. " GB")
        table.insert(infoList, "Free Internal Storage: ~" .. tostring(freeStorageGB) .. " GB")
    end)

    pcall(function()
        local maxMemMB = math.floor(java.lang.Runtime.getRuntime().maxMemory() / (1024 * 1024))
        table.insert(infoList, "App Max Allowed RAM (JVM): " .. tostring(maxMemMB) .. " MB")
    end)

    table.insert(infoList, "\n--- DISPLAY INFO ---")
    pcall(function()
        local wm = service.getSystemService(Context.WINDOW_SERVICE)
        local display = wm.getDefaultDisplay()
        local DisplayMetrics = luajava.bindClass("android.util.DisplayMetrics")
        local metrics = DisplayMetrics()
        display.getRealMetrics(metrics)
        table.insert(infoList, "Screen Resolution: " .. tostring(metrics.widthPixels) .. " x " .. tostring(metrics.heightPixels))
        table.insert(infoList, "Screen Density (DPI): " .. tostring(metrics.densityDpi))
    end)

    table.insert(infoList, "\n--- SYSTEM STATUS ---")
    pcall(function()
        local uptimeMs = SystemClock.elapsedRealtime()
        local min = math.floor((uptimeMs / 1000) / 60)
        local hrs = math.floor(min / 60)
        table.insert(infoList, "System Uptime: " .. hrs .. " hours " .. (min % 60) .. " minutes")
    end)

    pcall(function()
        local BatteryManager = luajava.bindClass("android.os.BatteryManager")
        local bm = service.getSystemService(Context.BATTERY_SERVICE)
        local batteryLevel = tostring(bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)) .. "%"
        table.insert(infoList, "Current Battery Level: " .. batteryLevel)
    end)

    pcall(function()
        local isRooted = "No"
        local File = luajava.bindClass("java.io.File")
        if File("/system/bin/su").exists() or File("/system/xbin/su").exists() then isRooted = "Yes" end
        table.insert(infoList, "Device Rooted: " .. isRooted)
    end)

    if #infoList <= 5 then table.insert(infoList, "\n(Some details hidden by Android Security)") end
    showInfo("CPU & Advanced System Check", infoList)
    service.speak("Showing advanced system status.")
end

local function testNetworkStatus()
    stopAllSensors(true)
    local tm = service.getSystemService(Context.TELEPHONY_SERVICE)
    if tm then
        local opName = tm.getNetworkOperatorName()
        if opName == nil or opName == "" then service.speak("No SIM card found.")
        else service.speak("Network Active: " .. opName) end
    end
end

local function testNetworkSpeed()
    stopAllSensors(true)
    service.speak("Checking internet speed, please wait...")
    task(function()
        require "import"
        local URL = luajava.bindClass("java.net.URL")
        local Byte = luajava.bindClass("java.lang.Byte")
        local Array = luajava.bindClass("java.lang.reflect.Array")
        local start = os.time()
        local success, _ = pcall(function()
            local url = URL("https://speed.cloudflare.com/__down?bytes=1000000")
            local conn = url.openConnection()
            conn.setConnectTimeout(8000)
            conn.setReadTimeout(8000)
            conn.setRequestProperty("User-Agent", "Mozilla/5.0 (Android; Mobile)")
            local is = conn.getInputStream()
            local buffer = Array.newInstance(Byte.TYPE, 4096)
            while is.read(buffer) ~= -1 do end
            is.close()
        end)
        local duration = math.max(1, os.time() - start)
        if success then return math.floor((1 / duration) * 8) else return -1 end
    end, function(resultSpeed)
        if resultSpeed ~= -1 then
            showInfo("Internet Speed Result", {
                "1. Download Speed: " .. tostring(resultSpeed) .. " Mbps",
                "2. Status: Internet is working perfectly."
            })
            service.speak("Speed test complete. Your speed is " .. tostring(resultSpeed) .. " Mbps.")
        else
            showInfo("Error", {"Speed test failed. Please check your connection or server is busy."})
            service.speak("Speed test failed.")
        end
    end)
end

local function getRealTimeSpeed()
    stopAllSensors(true)
    service.speak("Starting live network meter...")
    task(function()
        require "import"
        local TrafficStats = luajava.bindClass("android.net.TrafficStats")
        local startBytes = tonumber(tostring(TrafficStats.getTotalRxBytes())) or 0
        os.execute("sleep 1")
        local endBytes = tonumber(tostring(TrafficStats.getTotalRxBytes())) or 0
        local diff = endBytes - startBytes
        if diff < 0 then diff = 0 end
        return string.format("%.2f", (diff * 8) / (1024 * 1024))
    end, function(speedMbps)
        showInfo("Live Network Meter", {
            "1. Live Internet Usage: " .. speedMbps .. " Mbps",
            "2. Status: Live data usage of your entire phone."
        })
        service.speak("Live speed is " .. speedMbps .. " Mbps")
    end)
end

-- ==================== NEW ADVANCED BATTERY DIAGNOSTICS ====================
local function testBatteryDeepHealth()
    stopAllSensors(true)
    local success, err = pcall(function()
        local BatteryManager = luajava.bindClass("android.os.BatteryManager")
        local bm = service.getSystemService(Context.BATTERY_SERVICE)
        local currentNow = bm.getIntProperty(BatteryManager.BATTERY_PROPERTY_CURRENT_NOW)
        
        local IntentFilter = luajava.bindClass("android.content.IntentFilter")
        local batteryStatus = service.registerReceiver(nil, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        
        local volt, temp, healthInt, pluggedInt, tech = 0, 0, 1, 0, "Unknown"
        
        if batteryStatus then
            volt = batteryStatus.getIntExtra("voltage", 0) / 1000
            temp = batteryStatus.getIntExtra("temperature", 0) / 10
            healthInt = batteryStatus.getIntExtra("health", 1)
            pluggedInt = batteryStatus.getIntExtra("plugged", 0)
            tech = batteryStatus.getStringExtra("technology") or "Unknown"
        end
        
        local healthStr = "Unknown"
        if healthInt == 2 then healthStr = "Good ðŸŸ¢"
        elseif healthInt == 3 then healthStr = "Overheat ðŸ”´"
        elseif healthInt == 4 then healthStr = "Dead ðŸ”´"
        elseif healthInt == 5 then healthStr = "Over Voltage âš ï¸"
        elseif healthInt == 6 then healthStr = "Unspecified Failure âš ï¸"
        elseif healthInt == 7 then healthStr = "Cold â„ï¸"
        end
        
        local pluggedStr = "On Battery (Discharging)"
        if pluggedInt == 1 then pluggedStr = "AC Charger Plugged"
        elseif pluggedInt == 2 then pluggedStr = "USB Charger Plugged"
        elseif pluggedInt == 4 then pluggedStr = "Wireless Charger Plugged"
        end
        
        local infoList = {
            "1. System Health Status: " .. healthStr,
            "2. Charging Status: " .. pluggedStr,
            "3. Battery Technology: " .. tech,
            "4. Battery Temperature: " .. tostring(temp) .. " Â°C",
            "5. Current Voltage: " .. tostring(volt) .. " V",
            "6. Current Flow: " .. tostring(math.abs(currentNow / 1000)) .. " mA"
        }
        
        showInfo("Advanced Battery Health", infoList)
        service.speak("Battery diagnostics complete. Health is " .. healthStr:gsub("[^%a%s]", ""))
    end)
    if not success then service.speak("Error loading advanced battery details.") end
end

-- ==================== MAIN UI DESIGN ====================
local layout = LinearLayout(service)
layout.setOrientation(LinearLayout.VERTICAL)
layout.setBackgroundColor(Color.parseColor("#FFFFFF"))

local scroll = ScrollView(service)
local scrollLayout = LinearLayout(service)
scrollLayout.setOrientation(LinearLayout.VERTICAL)
scrollLayout.setPadding(20, 20, 20, 20)

local title = TextView(service)
title.setText("System Analyzer B.2")
title.setTextSize(22)
title.setTextColor(Color.parseColor("#000000"))
title.setGravity(Gravity.CENTER)
title.setPadding(0, 0, 0, 25)
scrollLayout.addView(title)

local function createButton(text, onClickAction, isTitle)
    if isTitle then
        local tv = TextView(service)
        tv.setText(text)
        tv.setTextSize(16)
        tv.setTextColor(Color.parseColor("#555555"))
        tv.setPadding(0, 30, 0, 10)
        scrollLayout.addView(tv)
    else
        local btn = Button(service)
        btn.setText(text)
        btn.onClick = onClickAction
        scrollLayout.addView(btn)
    end
end

createButton("â–¶ HARDWARE SENSORS", nil, true)
createButton("Proximity Sensor (Call Screen)", function() startSensorTest(Sensor.TYPE_PROXIMITY, "Proximity") end)
createButton("Light Sensor (Brightness)", function() startSensorTest(Sensor.TYPE_LIGHT, "Light") end)
createButton("Accelerometer (6 Directions)", function() startSensorTest(Sensor.TYPE_ACCELEROMETER, "Accelerometer") end)
createButton("Gyroscope (Rotation)", function() startSensorTest(Sensor.TYPE_GYROSCOPE, "Gyroscope") end)
createButton("EMF Radar Sensor (1-Meter)", startEMFRadar)
createButton("Test Camera Hardware", testCameraHardware)
createButton("Test Fingerprint Sensor", testBiometricHardware)

createButton("â–¶ AUDIO & MIC", nil, true)
createButton("Standard Speaker Test (All)", function() testSpeakerChannel("all") end)
createButton("Dual Speaker Test", function() testSpeakerChannel("dual") end)
createButton("Test Microphone (3s Loopback)", testMicrophoneHardware)

createButton("â–¶ SOFTWARE & NETWORK", nil, true)
createButton("Check Software Info", testSoftwareDetails)
createButton("CPU & Advanced System Check", testAdvancedSystemInfo)
createButton("Check SIM Network", testNetworkStatus)
createButton("Check Network Speed", testNetworkSpeed)
createButton("Real-Time Phone Speed Meter", getRealTimeSpeed)

createButton("â–¶ BATTERY TOOLS", nil, true)
createButton("Deep Battery Diagnostics", function()
    if dialog then dialog.dismiss() end 
    Handler(Looper.getMainLooper()).postDelayed(function()
        testBatteryDeepHealth()
    end, 300)
end)

createButton("Find Battery Draining Apps", function()
    stopAllSensors(true)
    if dialog then dialog.dismiss() end 
    Handler(Looper.getMainLooper()).postDelayed(function()
        local intent = Intent(Intent.ACTION_POWER_USAGE_SUMMARY)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        pcall(function() service.startActivity(intent) end)
        service.speak("Opening battery settings.")
    end, 300)
end)

createButton("â–¶ ABOUT & SUPPORT", nil, true)
createButton("About & Information", showAboutInfo)

scroll.addView(scrollLayout)
scroll.setLayoutParams(LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.MATCH_PARENT, 1))
layout.addView(scroll)

local bottomLayout = LinearLayout(service)
bottomLayout.setOrientation(LinearLayout.HORIZONTAL)
bottomLayout.setGravity(Gravity.CENTER)
bottomLayout.setBackgroundColor(Color.parseColor("#EEEEEE"))

local btnStop = Button(service)
btnStop.setText("Stop Test")
btnStop.onClick = function() stopAllSensors(false) end
btnStop.setLayoutParams(LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1))
bottomLayout.addView(btnStop)

local btnExit = Button(service)
btnExit.setText("Exit")
btnExit.onClick = function() if dialog then dialog.dismiss() end end
btnExit.setLayoutParams(LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1))
bottomLayout.addView(btnExit)

layout.addView(bottomLayout)

dialog = AlertDialog.Builder(service).setView(layout).setCancelable(true).create()
dialog.getWindow().setType(2032) 
dialog.setOnDismissListener(luajava.createProxy("android.content.DialogInterface$OnDismissListener", {
    onDismiss = function(d)
        stopAllSensors(true) 
    end
}))

dialog.show()

-- Auto-check updates silently
pcall(function() checkForUpdates(true) end)

return true