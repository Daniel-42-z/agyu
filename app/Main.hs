module Main (main) where

import Data.Aeson (eitherDecode)
import Data.ByteString.Lazy.Char8 qualified as LBS
import Data.Time (getCurrentTime)
import System.Exit (ExitCode (..), exitFailure)
import System.IO (hPutStrLn, stderr)
import System.Process (readProcessWithExitCode)
import UsageProcess (UsageTable, formatUsageTable)

main :: IO ()
main = do
  (code, out, err) <- readProcessWithExitCode "agy" ["-p", "/usage", "--output-format", "json"] ""
  case code of
    ExitFailure n -> do
      hPutStrLn stderr ("agy failed with exit code " ++ show n ++ ": " ++ err)
      exitFailure
    ExitSuccess -> do
      now <- getCurrentTime
      case eitherDecode (LBS.pack out) :: Either String UsageTable of
        Left parseErr -> do
          hPutStrLn stderr ("Failed to parse usage JSON: " ++ parseErr)
          exitFailure
        Right table -> putStr (formatUsageTable now table)
