#COMPILE EXE
#DIM ALL

#DEBUG ERROR ON

#INCLUDE ONCE "WIN32API.INC"
#INCLUDE "UDPcomms.inc"                 ' load the UDP library
#INCLUDE "PB_Processes.inc"             ' load the processes library
#INCLUDE "PB_FileHandlingRoutines.inc"  ' file handling library
#INCLUDE "PB_Txt_ConfigFile.inc"        ' load the config file library
#INCLUDE "PB_shell.inc"                 ' load the Shell library
'
GLOBAL g_lngProccessorCount AS LONG
GLOBAL g_strTaskFolder AS STRING
'
%ThreadTerminated = 13    ' arbitary value for thread termination
'
ENUM Condition      ' Current condition of worker
  Active = 1        ' Awaiting work
  Processing        ' Processing work
  Completed         ' Completed work
  NotActive         ' Not available for work
END ENUM
'
TYPE udtTask
  lngCore AS LONG
  strTask AS STRING * 50
  lngRecordStart AS LONG
  lngRecordCount AS LONG
END TYPE
'
FUNCTION PBMAIN () AS LONG
  LOCAL strMessage AS STRING
  LOCAL lngCore AS LONG
  LOCAL strTask AS STRING
  LOCAL strConfigFile AS STRING
  LOCAL lngActiveThreads AS LONG
  LOCAL lngRunLoop AS LONG         ' true/false to run loop
  LOCAL lngThread AS LONG          ' thread loop
  LOCAL uTask AS udtTask           ' UDT for Task
  LOCAL lngResult AS LONG          ' result of Thread status
  LOCAL lngRecordStart AS LONG     ' Record to start at
  LOCAL lngRecordCount AS LONG     ' number of records to process
  '
  LOCAL strTempFolder AS STRING    ' path to the temp folder
  LOCAL strInputFile AS STRING     ' path and name of input file
  LOCAL strTaskFolderPath AS STRING ' path to the task folder
  '
  strTempFolder = funGetTempFolder() ' get the location of temp folder
  '
  IF funProcessCount(GetAppName)>1 THEN
  ' more than one version of this running ?
  ' exit this app
    EXIT FUNCTION
  END IF
  '
  strConfigFile = EXE.PATH$ & "TaskConfig.txt"
  '
  IF ISTRUE funTxtCfg_LoadFile(strConfigFile) THEN
  ' config file loaded - now get field values
    g_strUDPServer = funTxtCfg_GetValue("TaskLeader")
    g_strTaskFolder = funTxtCfg_GetValue("Tasks")
    '
  ELSE
    CON.STDOUT "Unable to load config file
    SLEEP 2000
    EXIT FUNCTION
  END IF
  '
  ' work out the number of processors
  g_lngProccessorCount = funProcessorCount
  ' and the computer name
  g_strThisComputer = funPCComputerName
  '
  ' prep the threads array
  DIM a_lngThreads(1 TO g_lngProccessorCount) AS LONG
  DIM a_strTaskID(1 TO g_lngProccessorCount) AS STRING
  '
  ' set amber colour and report
  COLOR 14,0
  PREFIX "con.stdout "
    "Launching " & g_strThisComputer
    "With " & FORMAT$(g_lngProccessorCount) & " cores"
  END PREFIX
  '
  lngRunLoop = %TRUE ' set to loop
  '
  WHILE ISTRUE lngRunLoop
  ' now launch each of the Worker Cores
    FOR lngCore = 1 TO g_lngProccessorCount
      ' query the Task Leader to report status
      '
      ' is core already processing?
      IF a_lngThreads(lngCore) > 0 THEN
      ' thread already launched or already completed
        SLEEP 100
        ITERATE  ' check next core
      END IF
      '
      strMessage = funQueryUDPServer("ACTIVE|" & FORMAT$(lngCore))
      '
      CON.STDOUT strMessage
      'SLEEP 2000 ' ## TEMP delay ##
      '
      ' work out what to do with the message that has come back
      SELECT CASE PARSE$(strMessage,"|",1)
        CASE "### ACCEPTED ###"
        ' accepted but no task awaiting
          CON.STDOUT "No tasks available"
        CASE "### TASK ###"
        ' accepted and given task
          CON.STDOUT "Task Assigned"
          '
          strTask = PARSE$(strMessage,"|",2)
          '
          IF TRIM$(strTask) <> "" THEN
          ' only if there is a task specified
            lngRecordStart = VAL(PARSE$(strMessage,"|",3))
            lngRecordCount = VAL(PARSE$(strMessage,"|",4))
            '
            funLogActivity(lngCore,lngRecordStart,strTask, strMessage)
            '
            ' store task ID
            a_strTaskID(lngCore) = strTask
            '
            ' tell worker leader that we are now processing the Task given
            strMessage = funQueryUDPServer("PROCESSING|" & FORMAT$(lngCore) & _
                                           "|" & strTask)
            '
            ' processing code goes here
            PREFIX "uTask."
              lngCore = lngCore
              strTask = strTask
              lngRecordStart = lngRecordStart
              lngRecordCount = lngRecordCount
            END PREFIX
            '
            ' is this the first core?
            IF lngCore = 1 THEN
            ' if so copy the input file to temp folder
            '
            ' get name and location of the task config file
              strTaskFolderPath = "\\" & g_strUDPServer & "\" & _
                                     g_strTaskFolder & "\" & _
                                     strTask & "\"
              strConfigFile =  strTaskFolderPath & strTask & ".cfg"
              '
              IF ISTRUE funTxtCfg_LoadFile(strConfigFile) THEN
              ' read task data in and get name of input file
                strInputFile = funTxtCfg_GetValue("Input")
                ' copy file into the temp folder
                IF ISFALSE ISFOLDER(strTempFolder & "TaskWorker") THEN
                  MKDIR strTempFolder & "TaskWorker"
                END IF
                '
                ERRCLEAR
                FILECOPY strTaskFolderPath & strInputFile, _
                         strTempFolder & "TaskWorker\" & strInputFile
                IF ERR = 0 THEN
                ' no error when copying
                  funLogActivity(lngCore,0,strTask, TIME$ & " Input file copied to " & _
                                 strTempFolder & "TaskWorker\" & strInputFile)
                ELSE
                  funLogActivity(lngCore,0,strTask, TIME$ & " Input file error " & ERROR$(ERR))
                END IF
                '
              END IF
            '
            END IF
            '
            THREAD CREATE funExecutionThread(BYVAL VARPTR(uTask)) TO a_lngThreads(lngCore)
            '
          END IF
      END SELECT
      '
    NEXT lngCore
    '
    ' check for threads still running?
    lngRunLoop = %FALSE ' assume not running
    '
    FOR lngThread = 1 TO UBOUND(a_lngThreads)
    ' check the status of the thread
      THREAD STATUS a_lngThreads(lngThread) TO lngResult
      CON.STDOUT "Thread " & FORMAT$(lngThread) & " Status = " & FORMAT$(lngResult)
      '
      IF lngResult = %ThreadTerminated THEN
      ' if marked as terminated
        a_lngThreads(lngThread) = %ThreadTerminated
        THREAD CLOSE a_lngThreads(lngThread) TO lngResult
        ' get Task ID
        strTask = a_strTaskID(lngThread)
        '
        ' and report to Task Leader
        strMessage = funQueryUDPServer("COMPLETED|" & FORMAT$(lngThread) & _
                                       "|" & strTask)
        '
        SLEEP 500
        '
      END IF
      '
      IF a_lngThreads(lngThread) > 0 AND _
         a_lngThreads(lngThread) <> %ThreadTerminated THEN
      ' at least one thread still processing
        CON.STDOUT "Thread " & FORMAT$(lngThread) & " still running"
        lngRunLoop = %TRUE
      END IF
      '
    NEXT lngThread
    '
  WEND
  '
  ' attempt to wipe the input file in the temp folder
  IF strInputFile <> "" THEN
  ' if the input file has been defined and copied
    TRY
      ERRCLEAR
      KILL strTempFolder & "TaskWorker\" & strInputFile
      funLogActivity(1,0,strTask, TIME$ & " Input file deleted from " & _
                                   strTempFolder & "TaskWorker\" & strInputFile)
    CATCH
      funLogActivity(1,0,strTask, TIME$ & " Unable to delete Input file from " & _
                                   strTempFolder & "TaskWorker\" & strInputFile & _
                                   $CRLF & ERROR$(ERR))
    FINALLY
    END TRY
  END IF
  '
  SLEEP 5000
  '
END FUNCTION
'
FUNCTION funLogActivity(lngCore AS LONG, _
                        lngRecordStart AS LONG, _
                        strTask AS STRING, _
                        strMessage AS STRING) AS LONG
' log this threads activity - for this task
  LOCAL strLogFile AS STRING         ' name/path of the logfile
  LOCAL strResultsFolder AS STRING   ' results folder
  LOCAL strData AS STRING            ' data to log
  '
  'strResultsFolder = "\\" & g_strUDPServer & "\" & _
  '                 g_strTaskFolder & "\" & _
  '                 strTask & "\"
                   '
  strResultsFolder = g_strThisComputer & "_" & _
                     FORMAT$(lngCore) & "_"
                     '
  strLogfile = strResultsFolder & "LOG_" & _
               FORMAT$(lngRecordStart) & ".txt"
               '
  strData = strMessage
  '
  funAppendToFile strLogfile, strData
  '
END FUNCTION
'
FUNCTION funProcessorCount() AS LONG
' return the core count
  '
  FUNCTION = VAL(ENVIRON$("NUMBER_OF_PROCESSORS"))
'
END FUNCTION
'
THREAD FUNCTION funExecutionThread(BYVAL pTask AS udtTask POINTER) AS LONG
' run this thread for this core and task
  LOCAL lngCore AS LONG
  LOCAL strTask AS STRING        ' task name
  LOCAL strConfigFile AS STRING  ' name an location of config file for task
  LOCAL strResultsFolder AS STRING ' name and location of results folder
  LOCAL strExecutable AS STRING  ' name of the EXE to run
  LOCAL lngRecordStart AS LONG   ' Record to start at
  LOCAL lngRecordCount AS LONG   ' number of records to process
  '
  LOCAL strCMD AS STRING         ' command string for processing app
  '
  LOCAL uTask AS udtTask  ' set up a local type
  uTask = @pTask          ' copy the details to a local copy
  '
  lngCore = uTask.lngCore
  strTask = TRIM$(uTask.strTask)
  lngRecordStart = uTask.lngRecordStart
  lngRecordCount = uTask.lngRecordCount
  '
  ' log that the processing is ready to start
  strCMD = "Ready to start"
  funLogActivity(lngCore, _
                 lngRecordStart, _
                 strTask, _
                 strCMD)
                   '
  ' get name and location of the task config file
  strConfigFile = "\\" & g_strUDPServer & "\" & _
                   g_strTaskFolder & "\" & _
                   strTask & "\" & strTask & ".cfg"
                   '
  strResultsFolder = "\\" & g_strUDPServer & "\" & _
                   g_strTaskFolder & "\" & _
                   strTask & "\"
                   '
  IF ISTRUE funTxtCfg_LoadFile(strConfigFile) THEN
    strExecutable = strResultsFolder & _
                    funTxtCfg_GetValue("App")
    '
    ' pass details to EXE
    '
    ' build parameters
    strCMD = strExecutable & " " & _
              "/Config#" & $DQ & strConfigFile & $DQ & " " & _
              "/Start#" & $DQ & FORMAT$(lngRecordStart) & $DQ & " " & _
              "/Rows#" & $DQ & FORMAT$(lngRecordCount) & $DQ
    ' log that the processing is ready to start
    funLogActivity(lngCore, _
                   lngRecordStart, _
                   strTask, _
                   strCMD)
                   '
    ' and launch processing task
    funExecCmd strCMD & "",%CREATE_NO_WINDOW
    '
  ELSE
  ' unable to find config?
    funLogActivity(lngCore, _
                 lngRecordStart, _
                 strTask, _
                 "Config file not loaded")
  END IF
  '
  FUNCTION = %ThreadTerminated  ' set return value
  '
END FUNCTION
'
FUNCTION funGetTempFolder() AS STRING
' return the users temporary folder
  FUNCTION = ENVIRON$("TMP") & "\"
END FUNCTION
