' Bwre.vb - BWRE/1 engine for VB.NET (.NET Framework 4.0, VB 10).
' Library API: parse scene -> integer layout -> hit-test -> interaction -> canonical text.
Imports System
Imports System.Collections.Generic
Imports System.Globalization
Imports System.IO
Imports System.Text

Namespace Bwre

    Public Class BwreRect
        Public Id As String = ""
        Public Role As String = ""
        Public X As Integer
        Public Y As Integer
        Public W As Integer
        Public H As Integer

        Public Sub New()
        End Sub

        Public Sub New(id As String, role As String, x As Integer, y As Integer, w As Integer, h As Integer)
            Me.Id = id
            Me.Role = role
            Me.X = x
            Me.Y = y
            Me.W = w
            Me.H = h
        End Sub

        Public Function Contains(px As Integer, py As Integer) As Boolean
            Return px >= X AndAlso py >= Y AndAlso px < X + W AndAlso py < Y + H
        End Function
    End Class

    ' One split node's runtime record: split box, splitter box, available axis size.
    Public Class BwreSplit
        Public Id As String = ""
        Public Axis As Char = "h"c
        Public Ratio As Integer
        Public Box As BwreRect
        Public SRect As BwreRect
        Public Avail As Integer
    End Class

    ' Dock tree node: Kind 0 = panel leaf, 1 = split with two children.
    Public Class BwreNode
        Public Kind As Integer
        Public Name As String = ""
        Public Axis As Char = "h"c
        Public Ratio As Integer
        Public Child As Integer() = New Integer() {-1, -1}
        Public NChild As Integer
    End Class

    Public Class BwreScene
        Public Id As String = "scene"
        Public W As Integer = 800
        Public H As Integer = 600
        Public Dpi As String = "1"
        Public State As String = "normal"
        Public Active As Integer = 1
        Public Title As String = "BWRE"

        ' theme: the six numeric metrics drive layout, colours are for painting
        Public TitleH As Integer = 40
        Public TabH As Integer = 32
        Public PanelH As Integer = 28
        Public StatusH As Integer = 24
        Public SplitW As Integer = 6
        Public BtnW As Integer = 46
        Public Radius As Integer = 8
        Public Bg As String = "#1b1b1b"
        Public Chrome As String = "#2b2b2b"
        Public Border As String = "#090909"
        Public Text As String = "#d6d6d6"
        Public Accent As String = "#2d7ff9"
        Public Panel As String = "#232323"
        Public PanelHeader As String = "#2f2f2f"
        Public TabActive As String = "#3a3a3a"
        Public TabIdle As String = "#262626"
        Public BtnHover As String = "#3f3f3f"

        Public Nodes As List(Of BwreNode) = New List(Of BwreNode)()
        Public Root As Integer = -1

        Public Tabs As List(Of String) = New List(Of String)()
        Public ActiveTab As Integer

        Public MenuOpen As Integer
        Public MenuItems As List(Of String) = New List(Of String)()

        Public Hits As List(Of Integer()) = New List(Of Integer())()

        Public Function Clone() As BwreScene
            Dim c As BwreScene = DirectCast(MyBase.MemberwiseClone(), BwreScene)
            c.Nodes = New List(Of BwreNode)(Nodes)
            c.Tabs = New List(Of String)(Tabs)
            c.MenuItems = New List(Of String)(MenuItems)
            c.Hits = New List(Of Integer())(Hits)
            Return c
        End Function
    End Class

    Public Class BwreEvent
        Public Type As String = ""
        Public A As String = ""
        Public B As String = ""
        Public C As String = ""
    End Class

    Public Class BwreLayout
        Public Rects As List(Of BwreRect) = New List(Of BwreRect)()
        Public Splits As List(Of BwreSplit) = New List(Of BwreSplit)()
    End Class

    Public Class BwreRun
        Public Layout As BwreLayout = New BwreLayout()          ' final layout, after all events
        Public Hits As List(Of String) = New List(Of String)()  ' tokens against the initial layout
        Public Ops As List(Of String) = New List(Of String)()   ' operations in event order
        Public Active As Integer = 1
        Public State As String = "normal"
        Public ActiveTab As Integer
        Public Menu As Integer
        Public Ratios As Integer() = New Integer(63) {}         ' by splitter number, -1 when absent
    End Class

    Public Module BwreEngine
        Public Const Spec As String = "BWRE/1"
        Public Const MinChild As Integer = 120
        Public Const Resize As Integer = 6

        Private Const DragNone As Integer = 0
        Private Const DragMove As Integer = 1
        Private Const DragResize As Integer = 2
        Private Const DragSplitter As Integer = 3

        Public Function FDiv(a As Integer, b As Integer) As Integer   ' floor(a/b), b > 0
            Dim q As Integer = a \ b
            If (a Mod b) <> 0 AndAlso ((a < 0) <> (b < 0)) Then q -= 1
            Return q
        End Function

        Public Function Clamp(v As Integer, lo As Integer, hi As Integer) As Integer
            If v < lo Then Return lo
            If v > hi Then Return hi
            Return v
        End Function

        Private Function ToInt(s As String) As Integer
            If String.IsNullOrEmpty(s) Then Return 0
            Dim v As Integer
            If Integer.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, v) Then Return v
            Return 0
        End Function

        ' "0.72" -> 720 by decimal-string parsing, never by float rounding.
        Public Function Permille(src As String) As Integer
            Dim s As String = If(src, "").Trim()
            Dim neg As Boolean = False
            Dim i As Integer = 0
            If i < s.Length AndAlso s(i) = "-"c Then
                neg = True
                i += 1
            End If
            Dim ip As Long = 0
            While i < s.Length AndAlso s(i) >= "0"c AndAlso s(i) <= "9"c
                ip = ip * 10 + (AscW(s(i)) - 48)
                i += 1
            End While
            Dim fp As Long = 0
            If i < s.Length AndAlso s(i) = "."c Then
                i += 1
                Dim buf(2) As Char
                For k As Integer = 0 To 2
                    If i < s.Length Then
                        buf(k) = s(i)
                        i += 1
                    Else
                        buf(k) = "0"c
                    End If
                Next
                For k As Integer = 0 To 2
                    If buf(k) < "0"c OrElse buf(k) > "9"c Then Exit For
                    fp = fp * 10 + (AscW(buf(k)) - 48)
                Next
            End If
            Dim v As Long = ip * 1000 + fp
            If neg Then v = -v
            Return CInt(v)
        End Function

        ' Whitespace separated tokens; "..." groups a token and \" is a literal quote.
        Public Function Tokenize(line As String) As List(Of String)
            Dim outp As New List(Of String)()
            Dim i As Integer = 0
            While i < line.Length
                While i < line.Length AndAlso Char.IsWhiteSpace(line(i))
                    i += 1
                End While
                If i >= line.Length Then Exit While
                Dim s As New StringBuilder()
                If line(i) = """"c Then
                    i += 1
                    While i < line.Length AndAlso line(i) <> """"c
                        If line(i) = "\"c AndAlso i + 1 < line.Length Then i += 1
                        s.Append(line(i))
                        i += 1
                    End While
                    If i < line.Length Then i += 1
                Else
                    While i < line.Length AndAlso Not Char.IsWhiteSpace(line(i))
                        s.Append(line(i))
                        i += 1
                    End While
                End If
                outp.Add(s.ToString())
            End While
            Return outp
        End Function

        Private Function Lines(text As String) As String()
            Return text.Replace(vbCrLf, vbLf).Split(ChrW(10))
        End Function

        Public Function ParseScene(text As String) As BwreScene
            Dim sc As New BwreScene()
            Dim stack As New List(Of Integer)()
            For Each raw As String In Lines(text)
                Dim line As String = raw.Trim()
                If line.Length = 0 OrElse line(0) = "#"c Then Continue For
                Dim t As List(Of String) = Tokenize(line)
                If t.Count = 0 Then Continue For
                Dim k As String = t(0)
                If k = "scene" Then
                    sc.Id = At(t, 1)
                    sc.W = ToInt(At(t, 2))
                    sc.H = ToInt(At(t, 3))
                    sc.Dpi = At(t, 4)
                    sc.State = At(t, 5)
                    sc.Active = ToInt(At(t, 6))
                    If At(t, 7).Length = 0 Then
                        sc.Title = "BWRE"
                    Else
                        sc.Title = At(t, 7)
                    End If
                ElseIf k = "theme" Then
                    For i As Integer = 1 To t.Count - 1
                        Dim eq As Integer = t(i).IndexOf("="c)
                        If eq <= 0 Then Continue For
                        Dim key As String = t(i).Substring(0, eq)
                        Dim val As String = t(i).Substring(eq + 1)
                        Dim iv As Integer = ToInt(val)
                        Select Case key
                            Case "bg" : sc.Bg = val
                            Case "chrome" : sc.Chrome = val
                            Case "border" : sc.Border = val
                            Case "text" : sc.Text = val
                            Case "accent" : sc.Accent = val
                            Case "panel" : sc.Panel = val
                            Case "panelHeader" : sc.PanelHeader = val
                            Case "tabActive" : sc.TabActive = val
                            Case "tabIdle" : sc.TabIdle = val
                            Case "btnHover" : sc.BtnHover = val
                            Case "radius" : sc.Radius = iv
                            Case "titleH" : sc.TitleH = iv
                            Case "tabH" : sc.TabH = iv
                            Case "panelH" : sc.PanelH = iv
                            Case "statusH" : sc.StatusH = iv
                            Case "splitW" : sc.SplitW = iv
                            Case "btnW" : sc.BtnW = iv
                            ' unknown keys are ignored
                        End Select
                    Next
                ElseIf k = "dock" Then
                    Dim depth As Integer = ToInt(At(t, 1))
                    Dim nd As New BwreNode()
                    If At(t, 2) = "panel" Then
                        nd.Kind = 0
                        nd.Name = At(t, 3)
                    Else
                        nd.Kind = 1
                        If At(t, 2).Length > 0 Then nd.Axis = At(t, 2)(0)
                        nd.Ratio = Permille(At(t, 3))
                    End If
                    sc.Nodes.Add(nd)
                    Dim idx As Integer = sc.Nodes.Count - 1
                    While stack.Count > depth
                        stack.RemoveAt(stack.Count - 1)
                    End While
                    If depth = 0 Then
                        sc.Root = idx
                    Else
                        If stack.Count < depth Then Return sc    ' malformed tree
                        Dim par As Integer = stack(depth - 1)
                        If sc.Nodes(par).Kind <> 1 OrElse sc.Nodes(par).NChild >= 2 Then Return sc
                        sc.Nodes(par).Child(sc.Nodes(par).NChild) = idx
                        sc.Nodes(par).NChild += 1
                    End If
                    While stack.Count <= depth
                        stack.Add(-1)
                    End While
                    stack(depth) = idx
                ElseIf k = "tabs" Then
                    sc.Tabs.Clear()
                    For i As Integer = 2 To t.Count - 1
                        sc.Tabs.Add(t(i))
                    Next
                ElseIf k = "active" Then
                    sc.ActiveTab = ToInt(At(t, 1))
                ElseIf k = "menu" Then
                    sc.MenuOpen = ToInt(At(t, 1))
                    sc.MenuItems.Clear()
                    For i As Integer = 3 To t.Count - 1
                        sc.MenuItems.Add(t(i))
                    Next
                ElseIf k = "hits" Then
                    sc.Hits.Clear()
                ElseIf k = "hit" Then
                    sc.Hits.Add(New Integer() {ToInt(At(t, 1)), ToInt(At(t, 2))})
                End If
            Next
            Return sc
        End Function

        Private Function At(t As List(Of String), i As Integer) As String
            If i >= 0 AndAlso i < t.Count Then Return t(i)
            Return ""
        End Function

        Public Function ParseEvents(text As String) As List(Of BwreEvent)
            Dim outp As New List(Of BwreEvent)()
            For Each raw As String In Lines(text)
                Dim line As String = raw.Trim()
                If line.Length = 0 OrElse line(0) = "#"c Then Continue For
                Dim t As List(Of String) = Tokenize(line)
                If t.Count = 0 Then Continue For
                Dim e As New BwreEvent()
                e.Type = t(0)
                e.A = At(t, 1)
                e.B = At(t, 2)
                e.C = At(t, 3)
                outp.Add(e)
            Next
            Return outp
        End Function

        Private Sub Push(L As BwreLayout, id As String, role As String, x As Integer, y As Integer, w As Integer, h As Integer)
            L.Rects.Add(New BwreRect(id, role, x, y, w, h))
        End Sub

        ' ratios may be Nothing; otherwise ratios(k) overrides splitter k's ratio.
        Public Function Build(sc As BwreScene, ratios As Integer()) As BwreLayout
            Dim L As New BwreLayout()
            Dim W As Integer = sc.W
            Dim H As Integer = sc.H
            Dim bw As Integer = sc.BtnW
            Push(L, "frame", "frame", 0, 0, W, H)
            Push(L, "titlebar", "titlebar", 0, 0, W, sc.TitleH)
            Push(L, "button.min", "button", W - 3 * bw, 0, bw, sc.TitleH)
            Push(L, "button.max", "button", W - 2 * bw, 0, bw, sc.TitleH)
            Push(L, "button.close", "button", W - bw, 0, bw, sc.TitleH)
            Push(L, "tabstrip", "tabstrip", 0, sc.TitleH, W, sc.TabH)

            Dim tx As Integer = 8
            For i As Integer = 0 To sc.Tabs.Count - 1
                ' JS string length == UTF-16 code units, which is exactly String.Length in .NET
                Dim tw As Integer = Clamp(60 + 7 * sc.Tabs(i).Length, 120, 220)
                If tx + tw > W - 8 Then tw = Math.Max(0, W - 8 - tx)
                Push(L, "tab." & i, "tab", tx, sc.TitleH, tw, sc.TabH)
                Push(L, "tabclose." & i, "tabclose", tx + tw - 24, sc.TitleH + FDiv(sc.TabH - 16, 2), 16, 16)
                tx += tw + 2
            Next

            Push(L, "statusbar", "statusbar", 0, H - sc.StatusH, W, sc.StatusH)
            Dim dy As Integer = sc.TitleH + sc.TabH
            Dim dh As Integer = H - dy - sc.StatusH
            Push(L, "docarea", "docarea", 0, dy, W, dh)

            If sc.Root >= 0 Then Walk(L, sc, sc.Root, New BwreRect("", "", 0, dy, W, dh), ratios)

            If sc.MenuOpen <> 0 Then
                Push(L, "menu", "menu", 8, sc.TitleH, 200, 32 * sc.MenuItems.Count)
                For i As Integer = 0 To sc.MenuItems.Count - 1
                    Push(L, "menu." & i, "menuitem", 8, sc.TitleH + i * 32, 200, 32)
                Next
            End If
            Return L
        End Function

        Private Sub Walk(L As BwreLayout, sc As BwreScene, idx As Integer, rect As BwreRect, ratios As Integer())
            Dim nd As BwreNode = sc.Nodes(idx)
            If nd.Kind = 0 Then
                Push(L, "panel." & nd.Name, "panel", rect.X, rect.Y, rect.W, rect.H)
                Push(L, "panelheader." & nd.Name, "panelheader", rect.X, rect.Y, rect.W, sc.PanelH)
                Return
            End If
            Dim horiz As Boolean = nd.Axis = "h"c
            Dim avail As Integer
            If horiz Then
                avail = rect.W - sc.SplitW
            Else
                avail = rect.H - sc.SplitW
            End If
            Dim sid As Integer = L.Splits.Count + 1
            Dim ratio As Integer = nd.Ratio
            If ratios IsNot Nothing AndAlso sid < ratios.Length AndAlso ratios(sid) >= 0 Then ratio = ratios(sid)
            Dim a As Integer = FDiv(avail * ratio + 500, 1000)
            Dim minc As Integer = Math.Min(MinChild, avail)
            a = Clamp(a, minc, avail - minc)

            Dim aRect As BwreRect
            Dim sRect As BwreRect
            Dim bRect As BwreRect
            If horiz Then
                aRect = New BwreRect("", "", rect.X, rect.Y, a, rect.H)
                sRect = New BwreRect("", "", rect.X + a, rect.Y, sc.SplitW, rect.H)
                bRect = New BwreRect("", "", rect.X + a + sc.SplitW, rect.Y, avail - a, rect.H)
            Else
                aRect = New BwreRect("", "", rect.X, rect.Y, rect.W, a)
                sRect = New BwreRect("", "", rect.X, rect.Y + a, rect.W, sc.SplitW)
                bRect = New BwreRect("", "", rect.X, rect.Y + a + sc.SplitW, rect.W, avail - a)
            End If
            Dim sp As New BwreSplit()
            sp.Id = sid.ToString(CultureInfo.InvariantCulture)
            sp.Axis = nd.Axis
            sp.Ratio = ratio
            sp.Box = rect
            sp.SRect = sRect
            sp.Avail = avail
            L.Splits.Add(sp)

            Walk(L, sc, nd.Child(0), aRect, ratios)
            Push(L, "splitter." & sp.Id, "splitter", sRect.X, sRect.Y, sRect.W, sRect.H)
            Walk(L, sc, nd.Child(1), bRect, ratios)
        End Sub

        Private Function Find(L As BwreLayout, id As String) As BwreRect
            For i As Integer = 0 To L.Rects.Count - 1
                If L.Rects(i).Id = id Then Return L.Rects(i)
            Next
            Return Nothing
        End Function

        Private Function FindSplit(L As BwreLayout, id As String) As BwreSplit
            For i As Integer = 0 To L.Splits.Count - 1
                If L.Splits(i).Id = id Then Return L.Splits(i)
            Next
            Return Nothing
        End Function

        ' Hit-test priority: menu, resize border, buttons, tabs, splitters,
        ' panel headers, tab strip, caption, status bar, client, outside.
        Public Function HitTest(sc As BwreScene, L As BwreLayout, x As Integer, y As Integer, state As String, menuOpen As Integer) As String
            If menuOpen <> 0 Then
                Dim menu As BwreRect = Find(L, "menu")
                If menu IsNot Nothing AndAlso menu.Contains(x, y) Then
                    For i As Integer = 0 To sc.MenuItems.Count - 1
                        Dim id As String = "menu." & i
                        Dim it As BwreRect = Find(L, id)
                        If it IsNot Nothing AndAlso it.Contains(x, y) Then Return id
                    Next
                    Return "menu"
                End If
            End If
            If state = "normal" AndAlso x >= 0 AndAlso x < sc.W AndAlso y >= 0 AndAlso y < sc.H Then
                Dim e As Integer = Resize
                Dim nearLeft As Boolean = x < e
                Dim nearRight As Boolean = x >= sc.W - e
                Dim nearTop As Boolean = y < e
                Dim nearBottom As Boolean = y >= sc.H - e
                If nearTop AndAlso nearLeft Then Return "resize.nw"
                If nearTop AndAlso nearRight Then Return "resize.ne"
                If nearBottom AndAlso nearLeft Then Return "resize.sw"
                If nearBottom AndAlso nearRight Then Return "resize.se"
                If nearTop Then Return "resize.n"
                If nearBottom Then Return "resize.s"
                If nearLeft Then Return "resize.w"
                If nearRight Then Return "resize.e"
            End If
            Dim buttons As String() = New String() {"button.close", "button.max", "button.min"}
            For i As Integer = 0 To buttons.Length - 1
                Dim rc As BwreRect = Find(L, buttons(i))
                If rc IsNot Nothing AndAlso rc.Contains(x, y) Then Return buttons(i)
            Next
            For i As Integer = 0 To sc.Tabs.Count - 1
                Dim c As BwreRect = Find(L, "tabclose." & i)
                If c IsNot Nothing AndAlso c.Contains(x, y) Then Return "tabclose." & i
                Dim tr As BwreRect = Find(L, "tab." & i)
                If tr IsNot Nothing AndAlso tr.Contains(x, y) Then Return "tab." & i
            Next
            For i As Integer = 0 To L.Splits.Count - 1
                If L.Splits(i).SRect.Contains(x, y) Then Return "splitter." & L.Splits(i).Id
            Next
            For i As Integer = 0 To L.Rects.Count - 1
                If L.Rects(i).Role = "panelheader" AndAlso L.Rects(i).Contains(x, y) Then Return L.Rects(i).Id
            Next
            Dim ts As BwreRect = Find(L, "tabstrip")
            If ts IsNot Nothing AndAlso ts.Contains(x, y) Then Return "tabstrip"
            Dim tb As BwreRect = Find(L, "titlebar")
            If tb IsNot Nothing AndAlso tb.Contains(x, y) Then Return "caption"
            Dim sb As BwreRect = Find(L, "statusbar")
            If sb IsNot Nothing AndAlso sb.Contains(x, y) Then Return "statusbar"
            If x >= 0 AndAlso y >= 0 AndAlso x < sc.W AndAlso y < sc.H Then Return "client"
            Return "outside"
        End Function

        Private Class BwreDrag
            Public Mode As Integer
            Public Edge As String = ""
            Public Sid As String = ""
            Public LastX As Integer
            Public LastY As Integer
            Public Snapped As Boolean     ' snap latch: one snap op per move drag
        End Class

        Public Function Run(sc0 As BwreScene, events As List(Of BwreEvent)) As BwreRun
            Dim sc As BwreScene = sc0.Clone()     ' tab close mutates the scene, like the reference
            Dim r As New BwreRun()
            Dim drag As New BwreDrag()
            Dim hover As String = Nothing
            For i As Integer = 0 To r.Ratios.Length - 1
                r.Ratios(i) = -1
            Next

            r.Active = sc.Active
            r.State = sc.State
            r.ActiveTab = sc.ActiveTab
            r.Menu = sc.MenuOpen

            ' H lines are computed against the initial layout
            Dim L0 As BwreLayout = Build(sc, Nothing)
            For i As Integer = 0 To sc.Hits.Count - 1
                r.Hits.Add(HitTest(sc, L0, sc.Hits(i)(0), sc.Hits(i)(1), sc.State, sc.MenuOpen))
            Next
            For i As Integer = 0 To L0.Splits.Count - 1
                Dim id As Integer = ToInt(L0.Splits(i).Id)
                If id >= 0 AndAlso id < r.Ratios.Length Then r.Ratios(id) = L0.Splits(i).Ratio
            Next

            For Each e As BwreEvent In events
                Dim px As Integer = ToInt(e.A)
                Dim py As Integer = ToInt(e.B)
                If e.Type = "down" Then
                    Dim Lc As BwreLayout = Build(sc, r.Ratios)
                    Dim tok As String = HitTest(sc, Lc, px, py, r.State, r.Menu)
                    If r.Active = 0 Then
                        r.Active = 1
                        OpPush(r, "activate")
                    End If
                    If r.Menu <> 0 AndAlso Not tok.StartsWith("menu", StringComparison.Ordinal) Then
                        r.Menu = 0
                        OpPush(r, "menu.close")
                        Lc = Build(sc, r.Ratios)
                        tok = HitTest(sc, Lc, px, py, r.State, r.Menu)
                    End If
                    If tok = "caption" OrElse tok = "tabstrip" Then
                        drag.Mode = DragMove
                        drag.LastX = px
                        drag.LastY = py
                        drag.Snapped = False
                        OpPush(r, "drag.start move")
                    ElseIf tok.StartsWith("resize.", StringComparison.Ordinal) Then
                        drag.Mode = DragResize
                        drag.Edge = tok.Substring(7)
                        drag.LastX = px
                        drag.LastY = py
                        OpPush(r, "resize.start " & drag.Edge)
                    ElseIf tok = "button.min" Then
                        r.State = "minimized"
                        OpPush(r, "minimize")
                    ElseIf tok = "button.max" Then
                        If r.State = "maximized" Then
                            r.State = "normal"
                            OpPush(r, "restore")
                        Else
                            r.State = "maximized"
                            OpPush(r, "maximize")
                        End If
                    ElseIf tok = "button.close" Then
                        OpPush(r, "close")
                    ElseIf tok.StartsWith("tabclose.", StringComparison.Ordinal) Then
                        Dim i As Integer = ToInt(tok.Substring(9))
                        OpPush(r, "close-tab " & i)
                        If i >= 0 AndAlso i < sc.Tabs.Count Then sc.Tabs.RemoveAt(i)
                        r.ActiveTab = Clamp(r.ActiveTab, 0, Math.Max(0, sc.Tabs.Count - 1))
                        If sc.Tabs.Count = 0 Then OpPush(r, "close")
                    ElseIf tok.StartsWith("tab.", StringComparison.Ordinal) Then
                        r.ActiveTab = ToInt(tok.Substring(4))
                        OpPush(r, "activate-tab " & r.ActiveTab)
                    ElseIf tok.StartsWith("splitter.", StringComparison.Ordinal) Then
                        drag.Mode = DragSplitter
                        drag.Sid = tok.Substring(9)
                        drag.LastX = px
                        drag.LastY = py
                        OpPush(r, "splitter.start " & drag.Sid)
                    ElseIf tok.StartsWith("panelheader.", StringComparison.Ordinal) Then
                        OpPush(r, "panel.drag " & tok.Substring(12))
                    ElseIf tok.StartsWith("menu.", StringComparison.Ordinal) Then
                        OpPush(r, "menu.command " & tok.Substring(5))
                        r.Menu = 0
                    End If
                ElseIf e.Type = "move" Then
                    If drag.Mode = DragMove Then
                        Dim dx As Integer = px - drag.LastX
                        Dim dy As Integer = py - drag.LastY
                        drag.LastX = px
                        drag.LastY = py
                        OpPush(r, "window.move " & dx & " " & dy)
                        If Not drag.Snapped Then
                            If py <= 6 Then
                                OpPush(r, "snap.top")
                                drag.Snapped = True
                            ElseIf px <= 6 Then
                                OpPush(r, "snap.left")
                                drag.Snapped = True
                            ElseIf px >= sc.W - 6 Then
                                OpPush(r, "snap.right")
                                drag.Snapped = True
                            End If
                        End If
                    ElseIf drag.Mode = DragResize Then
                        Dim dx As Integer = px - drag.LastX
                        Dim dy As Integer = py - drag.LastY
                        drag.LastX = px
                        drag.LastY = py
                        OpPush(r, "resize " & drag.Edge & " " & dx & " " & dy)
                    ElseIf drag.Mode = DragSplitter Then
                        Dim Lc As BwreLayout = Build(sc, r.Ratios)
                        Dim sp As BwreSplit = FindSplit(Lc, drag.Sid)
                        If sp IsNot Nothing Then
                            Dim pos As Integer
                            If sp.Axis = "h"c Then
                                pos = px - sp.Box.X
                            Else
                                pos = py - sp.Box.Y
                            End If
                            Dim ratio As Integer = Clamp(FDiv(1000 * pos + FDiv(sp.Avail, 2), sp.Avail), 200, 800)
                            Dim sid As Integer = ToInt(drag.Sid)
                            If sid >= 0 AndAlso sid < r.Ratios.Length Then r.Ratios(sid) = ratio
                            OpPush(r, "splitter " & drag.Sid & " " & ratio)
                        End If
                    Else
                        Dim Lc As BwreLayout = Build(sc, r.Ratios)
                        Dim tok As String = HitTest(sc, Lc, px, py, r.State, r.Menu)
                        If hover Is Nothing OrElse tok <> hover Then
                            hover = tok
                            OpPush(r, "hover " & tok)
                        End If
                    End If
                ElseIf e.Type = "up" Then
                    If drag.Mode <> DragNone Then
                        If drag.Mode = DragMove Then
                            OpPush(r, "drag.end")
                        ElseIf drag.Mode = DragResize Then
                            OpPush(r, "resize.end")
                        Else
                            OpPush(r, "splitter.end")
                        End If
                        drag.Mode = DragNone
                    End If
                ElseIf e.Type = "dbl" Then
                    Dim Lc As BwreLayout = Build(sc, r.Ratios)
                    Dim tok As String = HitTest(sc, Lc, px, py, r.State, r.Menu)
                    If tok = "caption" OrElse tok = "tabstrip" Then
                        If r.State = "maximized" Then
                            r.State = "normal"
                            OpPush(r, "restore")
                        Else
                            r.State = "maximized"
                            OpPush(r, "maximize")
                        End If
                    End If
                ElseIf e.Type = "key" Then
                    If e.A = "Escape" AndAlso r.Menu <> 0 Then
                        r.Menu = 0
                        OpPush(r, "menu.close")
                    ElseIf e.A = "F11" Then
                        If r.State = "maximized" Then
                            r.State = "normal"
                            OpPush(r, "restore")
                        Else
                            r.State = "maximized"
                            OpPush(r, "maximize")
                        End If
                    End If
                End If
            Next
            r.Layout = Build(sc, r.Ratios)
            Return r
        End Function

        Private Sub OpPush(r As BwreRun, op As String)
            If r.Ops.Count < 256 Then r.Ops.Add(op)
        End Sub

        ' Canonical BWRE/1 text (spec section 8).
        Public Function Emit(sc As BwreScene, events As List(Of BwreEvent), lang As String) As String
            Dim r As BwreRun = Run(sc, events)
            Dim sb As New StringBuilder()
            sb.Append(Spec).Append(" "c).Append(lang).Append(ChrW(10))
            For i As Integer = 0 To r.Layout.Rects.Count - 1
                Dim rc As BwreRect = r.Layout.Rects(i)
                sb.Append("L ").Append(rc.Id).Append(" "c).Append(rc.Role).Append(" "c)
                sb.Append(rc.X).Append(" "c).Append(rc.Y).Append(" "c)
                sb.Append(rc.W).Append(" "c).Append(rc.H).Append(ChrW(10))
            Next
            For i As Integer = 0 To r.Hits.Count - 1
                sb.Append("H ").Append(sc.Hits(i)(0)).Append(" "c).Append(sc.Hits(i)(1)).Append(" "c)
                sb.Append(r.Hits(i)).Append(ChrW(10))
            Next
            For i As Integer = 0 To r.Ops.Count - 1
                sb.Append("O ").Append(r.Ops(i)).Append(ChrW(10))
            Next
            sb.Append("S active=")
            If r.Active <> 0 Then
                sb.Append(1)
            Else
                sb.Append(0)
            End If
            sb.Append(" state=").Append(r.State).Append(" tab=").Append(r.ActiveTab).Append(" menu=")
            If r.Menu <> 0 Then
                sb.Append(1)
            Else
                sb.Append(0)
            End If
            sb.Append(" ratios=")
            If r.Layout.Splits.Count = 0 Then
                sb.Append("-"c)
            Else
                For i As Integer = 0 To r.Layout.Splits.Count - 1
                    Dim s As BwreSplit = r.Layout.Splits(i)
                    Dim sid As Integer = ToInt(s.Id)
                    Dim ratio As Integer = s.Ratio
                    If sid >= 0 AndAlso sid < r.Ratios.Length AndAlso r.Ratios(sid) >= 0 Then ratio = r.Ratios(sid)
                    If i > 0 Then sb.Append(";"c)
                    sb.Append(s.Id).Append(":"c).Append(ratio)
                Next
            End If
            sb.Append(ChrW(10)).Append("END").Append(ChrW(10))
            Return sb.ToString()
        End Function

        Public Function ReadFile(path As String) As String
            Return File.ReadAllText(path, Encoding.UTF8)
        End Function
    End Module

End Namespace
