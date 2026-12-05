' Cli.vb - thin command line front end for the Bwre library.
' Reads a scene + event log, writes the canonical BWRE/1 text on stdout.
Imports System
Imports System.Collections.Generic
Imports System.IO
Imports System.Text
Imports Bwre

Namespace BwreCli
    Public Module Program

        Private Sub Usage()
            Console.Error.WriteLine("usage: BwreCli --scene <file> [--events <file>] [--lang <id>] [--out <file>]")
            Console.Error.WriteLine("       BwreCli --self-test")
        End Sub

        Public Function Main(args As String()) As Integer
            Dim scenePath As String = Nothing
            Dim eventsPath As String = Nothing
            Dim outPath As String = Nothing
            Dim lang As String = "vb"
            Dim selfTest As Boolean = False
            Dim i As Integer = 0
            While i < args.Length
                Dim a As String = args(i)
                If a = "--scene" AndAlso i + 1 < args.Length Then
                    i += 1
                    scenePath = args(i)
                ElseIf a = "--events" AndAlso i + 1 < args.Length Then
                    i += 1
                    eventsPath = args(i)
                ElseIf a = "--lang" AndAlso i + 1 < args.Length Then
                    i += 1
                    lang = args(i)
                ElseIf a = "--out" AndAlso i + 1 < args.Length Then
                    i += 1
                    outPath = args(i)
                ElseIf a = "--self-test" Then
                    selfTest = True
                ElseIf a = "--help" OrElse a = "-h" Then
                    Usage()
                    Return 0
                Else
                    Console.Error.WriteLine("unknown argument: " & a)
                    Return 2
                End If
                i += 1
            End While
            If selfTest Then Return RunSelfTest()
            If scenePath Is Nothing Then
                Usage()
                Return 2
            End If

            Try
                Dim sc As BwreScene = BwreEngine.ParseScene(BwreEngine.ReadFile(scenePath))
                Dim events As List(Of BwreEvent)
                If eventsPath IsNot Nothing Then
                    events = BwreEngine.ParseEvents(BwreEngine.ReadFile(eventsPath))
                Else
                    events = New List(Of BwreEvent)()
                End If
                Dim text As String = BwreEngine.Emit(sc, events, lang)
                If outPath IsNot Nothing Then
                    File.WriteAllText(outPath, text, New UTF8Encoding(False))
                Else
                    ' raw bytes: Console.Out would translate LF to CRLF on Windows
                    Dim bytes As Byte() = New UTF8Encoding(False).GetBytes(text)
                    Using s As Stream = Console.OpenStandardOutput()
                        s.Write(bytes, 0, bytes.Length)
                        s.Flush()
                    End Using
                End If
                Return 0
            Catch ex As IOException
                Console.Error.WriteLine("io error: " & ex.Message)
                Return 1
            End Try
        End Function

        Private Function Fail(msg As String) As Integer
            Console.Error.WriteLine("self-test failed: " & msg)
            Return 1
        End Function

        Private Function RunSelfTest() As Integer
            If BwreEngine.Permille("0.72") <> 720 Then Return Fail("permille 0.72")
            If BwreEngine.Permille("1") <> 1000 Then Return Fail("permille 1")
            If BwreEngine.Permille(".125") <> 125 Then Return Fail("permille .125")
            If BwreEngine.Permille("0.5") <> 500 Then Return Fail("permille 0.5")
            If BwreEngine.FDiv(7, 2) <> 3 Then Return Fail("fdiv 7/2")
            If BwreEngine.FDiv(-7, 2) <> -4 Then Return Fail("fdiv -7/2")
            If BwreEngine.Clamp(5, 1, 3) <> 3 Then Return Fail("clamp")

            Dim sc As BwreScene = BwreEngine.ParseScene(
                "scene main 900 600 1 normal 1 ""Self Test""" & ChrW(10) &
                "theme titleH=40 tabH=32 panelH=28 statusH=24 splitW=6 btnW=46" & ChrW(10) &
                "dock 0 h 0.72" & ChrW(10) &
                "dock 1 panel editor" & ChrW(10) &
                "dock 1 panel out" & ChrW(10) &
                "tabs 0 ""main.vb""" & ChrW(10) &
                "active 0" & ChrW(10) &
                "hit 100 80" & ChrW(10))
            Dim L As BwreLayout = BwreEngine.Build(sc, Nothing)
            If L.Splits.Count <> 1 Then Return Fail("split count")
            If L.Splits(0).Ratio <> 720 Then Return Fail("split ratio")
            Dim a As Integer = L.Splits(0).Box.W - 6
            Dim left As Integer = L.Splits(0).SRect.X
            If left <> BwreEngine.FDiv(a * 720 + 500, 1000) Then Return Fail("split width")
            Dim tok As String = BwreEngine.HitTest(sc, L, 100, 80, "normal", 0)
            If tok <> "panelheader.editor" Then Return Fail("hit " & tok)
            Dim text As String = BwreEngine.Emit(sc, New List(Of BwreEvent)(), "vb")
            If Not text.StartsWith("BWRE/1 vb" & ChrW(10)) Then Return Fail("emit header")
            If Not text.EndsWith(ChrW(10) & "END" & ChrW(10)) Then Return Fail("emit end")
            Console.Out.Write("self-test ok" & ChrW(10))
            Return 0
        End Function

    End Module
End Namespace
