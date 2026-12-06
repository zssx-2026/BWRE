-- BWRE/1 engine — Haskell port.
-- Layout is integer-only: ratios are permille integers (720 = 0.72) and split
-- sizes use a = floor((avail*permille + 500)/1000). No floating point anywhere.
module BWRE
  ( Scene (..), Dock (..), Rect (..), SplitInfo (..), Layout (..), Metrics (..)
  , Event (..)
  , parseScene, parseEvents, metrics, layout, hitTest, run, canonical, permille
  ) where

import Data.Char (digitToInt, isDigit, isSpace)
import Data.List (find, intercalate, isPrefixOf, stripPrefix)
import Data.Maybe (fromMaybe, listToMaybe)
import qualified Data.Map.Strict as M

-- | Minimum size of a split child, and the width of the invisible resize border.
minChild, resizeEdge :: Int
minChild = 120
resizeEdge = 6

clampI :: Int -> Int -> Int -> Int
clampI v a b = if v < a then a else if v > b then b else v

readIntDef :: String -> Int
readIntDef s = case s of
  ('-':r) -> negate (readU r)
  _ -> readU s
  where
    readU = foldl (\a c -> a * 10 + digitToInt c) 0 . takeWhile isDigit

-- | Decimal string to integer permille, by digit parsing only (never float).
permille :: String -> Int
permille s0 = if neg then negate v else v
  where
    s1 = dropWhile isSpace s0
    (neg, s2) = case s1 of
      ('-':r) -> (True, r)
      _ -> (False, s1)
    (ip0, fp0) = case break (== '.') s2 of
      (a, []) -> (a, "")
      (a, _:b) -> (a, b)
    ip = if null ip0 then "0" else ip0
    fp = take 3 (fp0 ++ "000")
    v = readU ip * 1000 + readU fp
    readU = foldl (\a c -> a * 10 + digitToInt c) 0 . takeWhile isDigit

trim :: String -> String
trim = dropWhile isSpace . reverse . dropWhile isSpace . reverse

tokenize :: String -> [String]
tokenize [] = []
tokenize (c:cs)
  | isSpace c = tokenize cs
  | c == '"' = let (s, rest) = quoted cs in s : tokenize rest
  | otherwise = let (s, rest) = break isSpace (c:cs) in s : tokenize rest

quoted :: String -> (String, String)
quoted [] = ("", "")
quoted ('\\':c:cs) = let (s, rest) = quoted cs in (c : s, rest)
quoted ('"':cs) = ("", cs)
quoted (c:cs) = let (s, rest) = quoted cs in (c : s, rest)

data Dock = DPanel String | DSplit Char Int [Dock] deriving (Show)

data Scene = Scene
  { scId :: String
  , scW :: Int
  , scH :: Int
  , scDpi :: String
  , scState :: String
  , scActive :: Int
  , scTitle :: String
  , scTheme :: M.Map String String
  , scDock :: Maybe Dock
  , scTabs :: [String]
  , scActiveTab :: Int
  , scMenuOpen :: Int
  , scMenuItems :: [String]
  , scHits :: [(Int, Int)]
  } deriving (Show)

data Metrics = Metrics
  { mTitleH :: Int, mTabH :: Int, mPanelH :: Int, mStatusH :: Int
  , mSplitW :: Int, mBtnW :: Int, mRadius :: Int
  } deriving (Show)

data Rect = Rect
  { rId :: String, rRole :: String, rX :: Int, rY :: Int, rW :: Int, rH :: Int
  } deriving (Show)

data SplitInfo = SplitInfo
  { spId :: Int, spAxis :: Char, spRatio :: Int
  , spRect :: Rect, spSRect :: Rect, spAvail :: Int
  } deriving (Show)

data Layout = Layout
  { lRects :: [Rect], lSplits :: [SplitInfo], lMetrics :: Metrics
  } deriving (Show)

data Event = Event { evType :: String, evA :: String, evB :: String } deriving (Show)

defaultTheme :: M.Map String String
defaultTheme = M.fromList
  [ ("bg", "#1b1b1b"), ("chrome", "#2b2b2b"), ("border", "#0e0e0e"), ("text", "#d6d6d6")
  , ("accent", "#2d7ff9"), ("panel", "#232323"), ("panelHeader", "#2f2f2f")
  , ("tabActive", "#3a3a3a"), ("tabIdle", "#262626"), ("btnHover", "#3f3f3f")
  , ("radius", "8"), ("titleH", "40"), ("tabH", "32"), ("panelH", "28")
  , ("statusH", "24"), ("splitW", "6"), ("btnW", "46")
  ]

atS :: Int -> [String] -> String
atS i xs = if length xs > i then xs !! i else ""

data RawNode = RawLeaf String | RawSplit Char Int

-- | Rebuild the depth-first dock lines into a tree; every split has 2 children.
buildTree :: Int -> [(Int, RawNode)] -> (Dock, [(Int, RawNode)])
buildTree _ [] = error "dock: truncated tree"
buildTree d ((dd, RawLeaf n) : rest)
  | dd /= d = error "dock: bad depth"
  | otherwise = (DPanel n, rest)
buildTree d ((dd, RawSplit ax r) : rest)
  | dd /= d = error "dock: bad depth"
  | otherwise =
      let (c1, r1) = buildTree (d + 1) rest
          (c2, r2) = buildTree (d + 1) r1
      in (DSplit ax r [c1, c2], r2)

addKV :: M.Map String String -> String -> M.Map String String
addKV m kv = case break (== '=') kv of
  (k, '=':v) | not (null k) -> M.insert k v m
  _ -> m

parseScene :: String -> Scene
parseScene text = sc { scDock = dock }
  where
    base = Scene
      { scId = "scene", scW = 800, scH = 600, scDpi = "1", scState = "normal"
      , scActive = 1, scTitle = "BWRE", scTheme = defaultTheme, scDock = Nothing
      , scTabs = [], scActiveTab = 0, scMenuOpen = 0, scMenuItems = [], scHits = []
      }
    (sc, dockLines) = foldl step (base, []) (lines text)
    dock = case dockLines of
      [] -> Nothing
      _ -> Just (fst (buildTree 0 dockLines))
    step (s, dl) raw =
      let l = trim raw
          t = tokenize l
      in if null l || head l == '#'
           then (s, dl)
           else case t of
             [] -> (s, dl)
             (k:_) -> case k of
               "scene" -> (s
                 { scId = atS 1 t, scW = readIntDef (atS 2 t), scH = readIntDef (atS 3 t)
                 , scDpi = atS 4 t, scState = atS 5 t, scActive = readIntDef (atS 6 t)
                 , scTitle = if length t > 7 then t !! 7 else "BWRE" }, dl)
               "theme" -> (s { scTheme = foldl addKV (scTheme s) (drop 1 t) }, dl)
               "dock" -> (s, dl ++ [parseDock t])
               "tabs" -> (s { scTabs = drop 2 t }, dl)
               "active" -> (s { scActiveTab = readIntDef (atS 1 t) }, dl)
               "menu" -> (s { scMenuOpen = readIntDef (atS 1 t), scMenuItems = drop 3 t }, dl)
               "hits" -> (s { scHits = [] }, dl)
               "hit" -> (s { scHits = scHits s ++ [(readIntDef (atS 1 t), readIntDef (atS 2 t))] }, dl)
               _ -> (s, dl)
      where

parseDock :: [String] -> (Int, RawNode)
parseDock t
  | atS 2 t == "panel" = (d, RawLeaf (atS 3 t))
  | null (atS 2 t) = error "dock: missing node kind"
  | otherwise = (d, RawSplit (head (atS 2 t)) (permille (atS 3 t)))
  where
    d = readIntDef (atS 1 t)

parseEvents :: String -> [Event]
parseEvents text =
  [ Event (atS 0 t) (atS 1 t) (atS 2 t)
  | raw <- lines text
  , let l = trim raw
  , not (null l), head l /= '#'
  , let t = tokenize l
  , not (null t)
  ]

metrics :: Scene -> Metrics
metrics sc = Metrics
  { mTitleH = th "titleH", mTabH = th "tabH", mPanelH = th "panelH"
  , mStatusH = th "statusH", mSplitW = th "splitW", mBtnW = th "btnW"
  , mRadius = th "radius"
  }
  where
    th k = readIntDef (M.findWithDefault "0" k (scTheme sc))

layout :: Scene -> M.Map Int Int -> Layout
layout sc overrides = Layout rects splits m
  where
    m = metrics sc
    w = scW sc
    h = scH sc
    bw = mBtnW m
    baseRects =
      [ Rect "frame" "frame" 0 0 w h
      , Rect "titlebar" "titlebar" 0 0 w (mTitleH m)
      , Rect "button.min" "button" (w - 3 * bw) 0 bw (mTitleH m)
      , Rect "button.max" "button" (w - 2 * bw) 0 bw (mTitleH m)
      , Rect "button.close" "button" (w - bw) 0 bw (mTitleH m)
      , Rect "tabstrip" "tabstrip" 0 (mTitleH m) w (mTabH m)
      ]
    tabRects = fst (foldl tabStep ([], 8) (zip [0 ..] (scTabs sc)))
    tabStep (acc, tx) (i, label) =
      let tw0 = clampI (60 + 7 * length label) 120 220
          tw = if tx + tw0 > w - 8 then max 0 (w - 8 - tx) else tw0
          ty = mTitleH m
          cx = tx + tw - 24
          cy = ty + quot (mTabH m - 16) 2
      in ( acc ++ [ Rect ("tab." ++ show i) "tab" tx ty tw (mTabH m)
                  , Rect ("tabclose." ++ show i) "tabclose" cx cy 16 16 ]
         , tx + tw + 2 )
    dy = mTitleH m + mTabH m
    dh = h - dy - mStatusH m
    docRect = Rect "docarea" "docarea" 0 dy w dh
    (dockRects, dockSplits) = case scDock sc of
      Nothing -> ([], [])
      Just d -> let (rs, ss, _) = walkDock d docRect 1 in (rs, ss)

    walkDock :: Dock -> Rect -> Int -> ([Rect], [SplitInfo], Int)
    walkDock (DPanel name) r n =
      ( [ Rect ("panel." ++ name) "panel" (rX r) (rY r) (rW r) (rH r)
        , Rect ("panelheader." ++ name) "panelheader" (rX r) (rY r) (rW r) (mPanelH m) ]
      , [], n )
    walkDock (DSplit ax ratio0 children) r n =
      let horiz = ax == 'h'
          avail = (if horiz then rW r else rH r) - mSplitW m
          ratio = M.findWithDefault ratio0 n overrides
          a0 = quot (avail * ratio + 500) 1000
          lo = min minChild avail
          hi = avail - min minChild avail
          a = clampI a0 lo hi
          aRect = if horiz
            then Rect "" "" (rX r) (rY r) a (rH r)
            else Rect "" "" (rX r) (rY r) (rW r) a
          sRect = if horiz
            then Rect "" "" (rX r + a) (rY r) (mSplitW m) (rH r)
            else Rect "" "" (rX r) (rY r + a) (rW r) (mSplitW m)
          bRect = if horiz
            then Rect "" "" (rX r + a + mSplitW m) (rY r) (avail - a) (rH r)
            else Rect "" "" (rX r) (rY r + a + mSplitW m) (rW r) (avail - a)
          (r1, s1, n1) = walkDock (children !! 0) aRect (n + 1)
          (r2, s2, n2) = walkDock (children !! 1) bRect n1
          si = SplitInfo n ax ratio r sRect avail
          sRectFull = Rect ("splitter." ++ show n) "splitter" (rX sRect) (rY sRect) (rW sRect) (rH sRect)
      in (r1 ++ [sRectFull] ++ r2, si : (s1 ++ s2), n2)

    menuRects = if scMenuOpen sc == 0 then [] else
      let mh = 32
          mw = 200
      in Rect "menu" "menu" 8 (mTitleH m) mw (mh * length (scMenuItems sc))
         : [ Rect ("menu." ++ show i) "menuitem" 8 (mTitleH m + i * mh) mw mh
           | i <- [0 .. length (scMenuItems sc) - 1] ]
    rects = baseRects ++ tabRects
            ++ [ Rect "statusbar" "statusbar" 0 (h - mStatusH m) w (mStatusH m)
               , docRect ]
            ++ dockRects ++ menuRects
    splits = dockSplits

-- | Half-open hit test, first match wins (menu > resize > buttons > tabs >
-- splitters > panel headers > chrome > client > outside).
hitTest :: Scene -> Layout -> Int -> Int -> String -> Int -> String
hitTest sc l x y st menuOpen =
  fromMaybe fallback (listToMaybe (menuRes ++ resizeRes ++ buttonRes ++ tabRes
                                   ++ splitRes ++ headerRes ++ chromeRes))
  where
    rects = lRects l
    findR i = find ((== i) . rId) rects
    insideR r = x >= rX r && y >= rY r && x < rX r + rW r && y < rY r + rH r
    insideS s = let r = spSRect s in x >= rX r && y >= rY r && x < rX r + rW r && y < rY r + rH r
    w = scW sc
    h = scH sc
    menuRes = case findR "menu" of
      Just mr | menuOpen /= 0, insideR mr ->
        [ fromMaybe "menu" (listToMaybe
            [ "menu." ++ show i
            | i <- [0 .. length (scMenuItems sc) - 1]
            , Just ir <- [findR ("menu." ++ show i)]
            , insideR ir ]) ]
      _ -> []
    resizeRes
      | st /= "normal" || x < 0 || x >= w || y < 0 || y >= h = []
      | otherwise =
          let e = resizeEdge
              lf = x < e
              rg = x >= w - e
              tp = y < e
              bt = y >= h - e
          in [ n | (True, n) <- zip
                   [ tp && lf, tp && rg, bt && lf, bt && rg, tp, bt, lf, rg ]
                   [ "resize.nw", "resize.ne", "resize.sw", "resize.se"
                   , "resize.n", "resize.s", "resize.w", "resize.e" ] ]
    buttonRes = [ i | i <- ["button.close", "button.max", "button.min"]
                    , Just r <- [findR i], insideR r ]
    tabRes = concat
      [ [ "tabclose." ++ show i | Just r <- [findR ("tabclose." ++ show i)], insideR r ]
        ++ [ "tab." ++ show i | Just r <- [findR ("tab." ++ show i)], insideR r ]
      | i <- [0 .. length (scTabs sc) - 1] ]
    splitRes = [ "splitter." ++ show (spId s) | s <- lSplits l, insideS s ]
    headerRes = [ "panelheader." ++ drop 12 (rId r)
                | r <- rects, rRole r == "panelheader", insideR r ]
    chromeRes =
      [ n | (True, n) <- zip
              [ maybe False insideR (findR "tabstrip")
              , maybe False insideR (findR "titlebar")
              , maybe False insideR (findR "statusbar") ]
              [ "tabstrip", "caption", "statusbar" ] ]
    fallback = if x >= 0 && y >= 0 && x < w && y < h then "client" else "outside"

data Drag = Drag
  { dMode :: String, dEdge :: String, dSid :: Int
  , dLastX :: Int, dLastY :: Int, dSnapped :: Bool
  } deriving (Show)

data RS = RS
  { rsScene :: Scene
  , rsActive :: Int
  , rsWinState :: String
  , rsTab :: Int
  , rsMenu :: Int
  , rsRatios :: M.Map Int Int
  , rsDrag :: Maybe Drag
  , rsHover :: Maybe String
  , rsOps :: [String]
  }

removeAt :: Int -> [a] -> [a]
removeAt i xs = let (a, b) = splitAt i xs in a ++ drop 1 b

toggleMax :: RS -> RS
toggleMax rs
  | rsWinState rs == "maximized" = rs { rsWinState = "normal", rsOps = "restore" : rsOps rs }
  | otherwise = rs { rsWinState = "maximized", rsOps = "maximize" : rsOps rs }

step :: RS -> Event -> RS
step rs (Event typ a b) = case typ of
  "down" -> handleDown rs x y
  "move" -> handleMove rs x y
  "up" -> handleUp rs
  "dbl" -> handleDbl rs x y
  "key" -> handleKey rs a
  _ -> rs
  where
    x = readIntDef a
    y = readIntDef b

handleDown :: RS -> Int -> Int -> RS
handleDown rs x y = dispatch rs2 tok x y
  where
    sc = rsScene rs
    tok0 = hitTest sc (layout sc (rsRatios rs)) x y (rsWinState rs) (rsMenu rs)
    rs1 = if rsActive rs == 0
            then rs { rsActive = 1, rsOps = "activate" : rsOps rs }
            else rs
    (rs2, tok) =
      if rsMenu rs1 /= 0 && not (isPrefixOf "menu" tok0)
        then ( rs1 { rsMenu = 0, rsOps = "menu.close" : rsOps rs1 }
             , hitTest sc (layout sc (rsRatios rs1)) x y (rsWinState rs1) 0 )
        else (rs1, tok0)

dispatch :: RS -> String -> Int -> Int -> RS
dispatch rs tok x y
  | tok == "caption" || tok == "tabstrip" =
      rs { rsDrag = Just (Drag "move" "" 0 x y False), rsOps = "drag.start move" : rsOps rs }
  | Just e <- stripPrefix "resize." tok =
      rs { rsDrag = Just (Drag "resize" e 0 x y False), rsOps = ("resize.start " ++ e) : rsOps rs }
  | tok == "button.min" = rs { rsWinState = "minimized", rsOps = "minimize" : rsOps rs }
  | tok == "button.max" = toggleMax rs
  | tok == "button.close" = rs { rsOps = "close" : rsOps rs }
  | Just i <- stripPrefix "tabclose." tok =
      let idx = readIntDef i
          sc' = (rsScene rs) { scTabs = removeAt idx (scTabs (rsScene rs)) }
          n = length (scTabs sc')
          at = clampI (rsTab rs) 0 (max 0 (n - 1))
          ops' = if n == 0
                   then "close" : ("close-tab " ++ show idx) : rsOps rs
                   else ("close-tab " ++ show idx) : rsOps rs
      in rs { rsScene = sc', rsTab = at, rsOps = ops' }
  | Just i <- stripPrefix "tab." tok =
      let idx = readIntDef i
      in rs { rsTab = idx, rsOps = ("activate-tab " ++ show idx) : rsOps rs }
  | Just s <- stripPrefix "splitter." tok =
      rs { rsDrag = Just (Drag "splitter" "" (readIntDef s) x y False)
         , rsOps = ("splitter.start " ++ s) : rsOps rs }
  | Just nm <- stripPrefix "panelheader." tok =
      rs { rsOps = ("panel.drag " ++ nm) : rsOps rs }
  | Just i <- stripPrefix "menu." tok =
      rs { rsMenu = 0, rsOps = ("menu.command " ++ i) : rsOps rs }
  | otherwise = rs

handleMove :: RS -> Int -> Int -> RS
handleMove rs x y = case rsDrag rs of
  Just d | dMode d == "move" ->
    let dx = x - dLastX d
        dy = y - dLastY d
        d' = d { dLastX = x, dLastY = y }
        ops1 = ("window.move " ++ show dx ++ " " ++ show dy) : rsOps rs
        w = scW (rsScene rs)
        (ops2, d'') =
          if dSnapped d then (ops1, d')
          else if y <= 6 then ("snap.top" : ops1, d' { dSnapped = True })
          else if x <= 6 then ("snap.left" : ops1, d' { dSnapped = True })
          else if x >= w - 6 then ("snap.right" : ops1, d' { dSnapped = True })
          else (ops1, d')
    in rs { rsDrag = Just d'', rsOps = ops2 }
  Just d | dMode d == "resize" ->
    let dx = x - dLastX d
        dy = y - dLastY d
        d' = d { dLastX = x, dLastY = y }
    in rs { rsDrag = Just d'
          , rsOps = ("resize " ++ dEdge d ++ " " ++ show dx ++ " " ++ show dy) : rsOps rs }
  Just d | dMode d == "splitter" ->
    let sc = rsScene rs
        lc = layout sc (rsRatios rs)
    in case find ((== dSid d) . spId) (lSplits lc) of
         Nothing -> rs
         Just sp ->
           let pos = if spAxis sp == 'h' then x - rX (spRect sp) else y - rY (spRect sp)
               avail = spAvail sp
               ratio = clampI (quot (1000 * pos + quot avail 2) avail) 200 800
           in rs { rsRatios = M.insert (dSid d) ratio (rsRatios rs)
                 , rsOps = ("splitter " ++ show (dSid d) ++ " " ++ show ratio) : rsOps rs }
  _ ->
    let sc = rsScene rs
        tok = hitTest sc (layout sc (rsRatios rs)) x y (rsWinState rs) (rsMenu rs)
    in if Just tok == rsHover rs then rs
       else rs { rsHover = Just tok, rsOps = ("hover " ++ tok) : rsOps rs }

handleUp :: RS -> RS
handleUp rs = case rsDrag rs of
  Nothing -> rs
  Just d ->
    let nm = if dMode d == "move" then "drag" else dMode d
    in rs { rsDrag = Nothing, rsOps = (nm ++ ".end") : rsOps rs }

handleDbl :: RS -> Int -> Int -> RS
handleDbl rs x y =
  let sc = rsScene rs
      tok = hitTest sc (layout sc (rsRatios rs)) x y (rsWinState rs) (rsMenu rs)
  in if tok == "caption" || tok == "tabstrip" then toggleMax rs else rs

handleKey :: RS -> String -> RS
handleKey rs k
  | k == "Escape" && rsMenu rs /= 0 = rs { rsMenu = 0, rsOps = "menu.close" : rsOps rs }
  | k == "F11" = toggleMax rs
  | otherwise = rs

-- | Run the interaction state machine and return the canonical body lines
-- (L..., H..., O..., S...). The H lines always use the initial layout.
run :: Scene -> [Event] -> [String]
run sc0 evs = lLines ++ hLines ++ oLines ++ [sLine]
  where
    l0 = layout sc0 M.empty
    hLines =
      [ "H " ++ show x ++ " " ++ show y ++ " "
        ++ hitTest sc0 l0 x y (scState sc0) (scMenuOpen sc0)
      | (x, y) <- scHits sc0 ]
    rs0 = RS sc0 (scActive sc0) (scState sc0) (scActiveTab sc0) (scMenuOpen sc0)
             (M.fromList [ (spId s, spRatio s) | s <- lSplits l0 ]) Nothing Nothing []
    rs = foldl step rs0 evs
    l = layout (rsScene rs) (rsRatios rs)
    lLines =
      [ "L " ++ rId r ++ " " ++ rRole r ++ " " ++ show (rX r) ++ " " ++ show (rY r)
        ++ " " ++ show (rW r) ++ " " ++ show (rH r)
      | r <- lRects l ]
    oLines = [ "O " ++ o | o <- reverse (rsOps rs) ]
    rat
      | null (lSplits l) = "-"
      | otherwise = intercalate ";"
          [ show (spId s) ++ ":" ++ show (M.findWithDefault (spRatio s) (spId s) (rsRatios rs))
          | s <- lSplits l ]
    sLine = "S active=" ++ show (rsActive rs) ++ " state=" ++ rsWinState rs
            ++ " tab=" ++ show (rsTab rs) ++ " menu=" ++ show (rsMenu rs)
            ++ " ratios=" ++ rat

canonical :: Scene -> [Event] -> String -> String
canonical sc evs lang = unlines (("BWRE/1 " ++ lang) : run sc evs ++ ["END"])
