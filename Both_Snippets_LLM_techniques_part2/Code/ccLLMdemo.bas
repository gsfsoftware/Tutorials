 #COMPILE EXE
#DIM ALL
'
#INCLUDE "win32api.inc"
'
GLOBAL g_astrVocab() AS STRING   ' vocabulary: g_astrVocab(id) =
'                                  the word for that token id
GLOBAL g_alngIds() AS LONG       ' Token ID for each word in vocab
'
$VocabFile = "Vocab.dat"         ' name of the store Vocab array
'
%MinWordCount = 1000             ' minimum size of word count
'
FUNCTION PBMAIN () AS LONG
  ' set colour to green foreground
  CON.COLOR 10,-1
  '
  LOCAL qDuration AS QUAD
  TIX qDuration
  '
  IF ISFALSE ISFILE(EXE.PATH$ & "Data\" & $VocabFile) THEN
  ' no file so try to create it
    IF ISTRUE funCreateVocabFile(EXE.PATH$ & "Data\" ) THEN
    ELSE
    END IF
  '
  ELSE
  ' load the Vocab file
  '
  END IF
  '
  TIX END qDuration
  CON.PRINT FORMAT$(qDuration,"#,###")
  '
  CON.PRINT "Press any key to exit"
  WAITKEY$
  '
END FUNCTION
'
FUNCTION funCreateVocabFile(strVocabFolder AS STRING) AS LONG
' create the vocabfile from raw text
  REDIM g_astrVocab( 1 TO %MinWordCount)
  '
  LOCAL strTextFile AS STRING
  LOCAL strData AS STRING
  '
   ' look for source text files
  strTextFile = DIR$(strVocabFolder & "*.txt",%NORMAL)
  WHILE strTextFile <> ""
    ' load the data from the file
    strData = funBinaryFileAsString(strVocabFolder & strTextFile)
    '
    IF strData <> "" THEN
    ' if we get some data
      CON.PRINT strTextFile & " file loaded"
      ' attempt to process it
      IF ISTRUE funProcessFile(strData) THEN
        CON.PRINT "Processed successfully
      ELSE
        CON.PRINT "Unable to process"
      END IF
      '
      ELSE
      CON.PRINT "Unable to load " & strTextFile
    END IF
    '
    strTextFile = DIR$
    '
  WEND
  '
  ' save the Vocab array to disk
  IF ISTRUE funArrayDump(strVocabFolder & $VocabFile, _
                         BYREF g_astrVocab(), _
                         %TRUE) THEN
  ' vocab saved
    CON.PRINT "Vocabulary array saved to file"
    FUNCTION = %TRUE
  ELSE
    CON.PRINT "unable to save Vocabulary"
  END IF
  '
END FUNCTION
'
FUNCTION funProcessFile(strData AS STRING) AS LONG
' process the text file
  LOCAL strWord AS STRING   ' actual word string
  LOCAL lngWord AS LONG     ' word count
  LOCAL lngWords AS LONG    ' number of words
  LOCAL lngTokenID AS LONG  ' token ID found
  STATIC lngV AS LONG       ' max token ID
  LOCAL lngVocabSize AS LONG ' current size of the vocabulary
  '
  lngVocabSize = UBOUND(g_astrVocab) ' get the current size of array
  '
  lngWords = PARSECOUNT(strData,ANY " .,;:!?")
  CON.PRINT FORMAT$(lngWords) & " words"
  '
  FOR lngWord = 1 TO lngWords
  ' get the word
    strWord = LCASE$(PARSE$(strData," ",lngWord))
    ' remove any ,.;:
    strWord = TRIM$(REMOVE$(strWord, ANY ".,;:!?"))
    ' if nothing left then go to next word
    IF strWord = "" THEN ITERATE
    '
    ' get token id
    lngTokenID = funTokenId_fast(strWord, lngVocabSize)
    '
    ' check and store word in vocabulary array
    IF lngTokenID = 0 THEN
    ' new word
      INCR lngV
      '
      IF lngV > lngVocabSize THEN
      ' increase Vocab array size
        lngVocabSize = lngVocabSize + 500
        REDIM PRESERVE g_astrVocab(1 TO lngVocabSize)
      END IF
      '
      g_astrVocab(lngV) = strWord
      lngTokenID = lngV
    ELSE
    ' existing word
    END IF
    '
  NEXT lngWord
  '
  FUNCTION = %TRUE
END FUNCTION
'
FUNCTION funTokenId(strWord AS STRING, _
                    lngVocabSize AS LONG) AS LONG
  ' Param strWord: the word to look up in the vocabulary
  LOCAL lngI AS LONG   ' loop counter over vocabulary entries
  FOR lngI = 1 TO lngVocabSize
    IF g_astrVocab(lngI) = strWord THEN
      FUNCTION = lngI
      EXIT FUNCTION
    ELSEIF g_astrVocab(lngI) = "" THEN
      FUNCTION = 0
      EXIT FUNCTION
    END IF
  NEXT
  FUNCTION = 0
END FUNCTION
'
FUNCTION funTokenID_fast(strWord AS STRING, _
                         lngVocabSize AS LONG) AS LONG
' using array scan
  LOCAL lngI AS LONG   ' loop counter over vocabulary entries
  ARRAY SCAN g_astrVocab() , = strWord, TO lngI
  FUNCTION = lngI
  '
END FUNCTION
'
FUNCTION funBinaryFileAsString(strFile AS STRING) AS STRING
' return a file as a string
  LOCAL lngFile AS LONG
  LOCAL strFileString AS STRING
  LOCAL lngSize AS LONG
  '
  TRY
    lngFile = FREEFILE
    OPEN strFile FOR BINARY LOCK SHARED AS #lngFile
    lngSize = LOF(#lngFile)
    GET$ lngFile, lngSize,strFileString
    '
    FUNCTION = strFileString
  CATCH
    FUNCTION = ""
  FINALLY
    CLOSE #lngFile
  END TRY
  '
END FUNCTION
'
FUNCTION funArrayDump(strFile AS STRING, _
                      BYREF a_strWork() AS STRING, _
                      OPTIONAL lngNoBlanks AS LONG) AS LONG
' save a one dimensional array to text file.
  LOCAL lngFile AS LONG
  LOCAL lngR AS LONG
  ' if true exclude saving blank data lines
  LOCAL lngExcludeBlankData AS LONG
  '
  IF ISFALSE ISMISSING(lngNoBlanks) THEN
    lngExcludeBlankData = lngNoBlanks
  ELSE
    lngExcludeBlankData = %FALSE
  END IF
  '
  lngFile = FREEFILE
  TRY
    OPEN strFile FOR OUTPUT AS #lngFile
    FOR lngR = LBOUND(a_strWork) TO UBOUND(a_strWork)
      IF ISTRUE lngExcludeBlankData AND TRIM$(a_strWork(lngR)) = "" THEN
      ' exclude blank lines
      ELSE
      ' otherwise print everything
        PRINT #lngFile, a_strWork(lngR)
      END IF
    NEXT lngR
    FUNCTION = %TRUE
  CATCH
    FUNCTION = %FALSE
    #IF %DEF(%PB_CC32)
      CON.STDOUT ERROR$
    #ENDIF
  FINALLY
    CLOSE #lngFile
  END TRY
  '
END FUNCTION
