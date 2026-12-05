-- Thin CLI over the BWRE library: reads a scene (+ optional events) and prints
-- the canonical BWRE/1 output.
module Main (main) where

import BWRE
import System.Environment (getArgs)
import System.Exit (exitFailure)
import System.IO

readUtf8 :: FilePath -> IO String
readUtf8 p = do
  h <- openFile p ReadMode
  hSetEncoding h utf8
  s <- hGetContents h
  _ <- return (length s)
  return s

parseArgs :: [String] -> (Maybe String, Maybe String, String)
parseArgs = go Nothing Nothing "haskell"
  where
    go sp ev lg [] = (sp, ev, lg)
    go _ ev lg ("--scene" : p : rest) = go (Just p) ev lg rest
    go sp _ lg ("--events" : p : rest) = go sp (Just p) lg rest
    go sp ev _ ("--lang" : p : rest) = go sp ev p rest
    go sp ev lg (_ : rest) = go sp ev lg rest

main :: IO ()
main = do
  hSetEncoding stdout utf8
  args <- getArgs
  let (sp, ev, lg) = parseArgs args
  case sp of
    Nothing -> do
      hPutStrLn stderr "usage: bwre --scene <path.scene> [--events <path.events>] [--lang <id>]"
      exitFailure
    Just p -> do
      text <- readUtf8 p
      evText <- case ev of
        Just q -> readUtf8 q
        Nothing -> return ""
      putStr (canonical (parseScene text) (parseEvents evText) lg)
