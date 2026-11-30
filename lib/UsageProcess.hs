{-# LANGUAGE OverloadedStrings #-}

module UsageProcess
  ( Usage (..),
    UsageTable (..),
    fiveHourWindow,
    weeklyWindow,
    formatUsage,
    formatUsageTable,
  )
where

import Data.Aeson (FromJSON (..), Object, Value (Object), withObject, (.:))
import Data.Aeson.Types (Parser)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Time (NominalDiffTime, UTCTime, diffUTCTime)
import Text.Printf (printf)

data Usage = Usage
  { remaining :: Float,
    reset :: UTCTime
  }
  deriving (Show, Eq)

data UsageTable = UsageTable
  { fiveHour :: Usage,
    weekly :: Usage,
    claudeFiveHour :: Usage,
    claudeWeekly :: Usage
  }
  deriving (Show, Eq)

instance FromJSON Usage where
  parseJSON = withObject "Usage" $ \o ->
    Usage
      <$> o .: "remaining_fraction"
      <*> o .: "reset_time"

instance FromJSON UsageTable where
  parseJSON = withObject "UsageResponse" $ \o -> do
    cmd <- o .: "command"
    dat <- cmd .: "data"
    groups :: [Object] <- dat .: "groups"
    bucketPairs <- concat <$> traverse parseGroupBuckets groups
    let bucketMap = Map.fromList bucketPairs
    UsageTable
      <$> lookupBucket "gemini-5h" bucketMap
      <*> lookupBucket "gemini-weekly" bucketMap
      <*> lookupBucket "3p-5h" bucketMap
      <*> lookupBucket "3p-weekly" bucketMap
    where
      parseGroupBuckets :: Object -> Parser [(String, Usage)]
      parseGroupBuckets g = do
        buckets :: [Object] <- g .: "buckets"
        traverse parseBucket buckets

      parseBucket :: Object -> Parser (String, Usage)
      parseBucket b = do
        bucketId <- b .: "id"
        usage <- parseJSON (Object b)
        pure (bucketId, usage)

      lookupBucket :: String -> Map String Usage -> Parser Usage
      lookupBucket key m = case Map.lookup key m of
        Just u -> pure u
        Nothing -> fail ("Missing usage bucket: " ++ key)

fiveHourWindow :: NominalDiffTime
fiveHourWindow = 5 * 3600

weeklyWindow :: NominalDiffTime
weeklyWindow = 7 * 24 * 3600

clamp01 :: Double -> Double
clamp01 = max 0 . min 1

renderBar :: Int -> Double -> Double -> String
renderBar width remFrac paceFrac =
  "[" ++ [charAt i | i <- [0 .. width - 1]] ++ "]"
  where
    remIdx :: Int
    remIdx = round (clamp01 remFrac * fromIntegral width)

    paceIdx :: Int
    paceIdx = min (width - 1) (max 0 (round (clamp01 paceFrac * fromIntegral (width - 1))))

    charAt :: Int -> Char
    charAt i
      | i == paceIdx = '│'
      | i < remIdx = '█'
      | otherwise = '░'

formatDuration :: NominalDiffTime -> String
formatDuration dt
  | totalMins <= 0 = "reset"
  | days > 0 = printf "%dd %02dh" days hours
  | hours > 0 = printf "%dh %02dm" hours mins
  | otherwise = printf "%dm" mins
  where
    totalMins :: Int
    totalMins = floor (dt / 60)

    days, hours, mins :: Int
    days = totalMins `div` (24 * 60)
    hours = (totalMins `mod` (24 * 60)) `div` 60
    mins = totalMins `mod` 60

formatUsage :: UTCTime -> NominalDiffTime -> String -> Usage -> String
formatUsage now window label u =
  printf
    "%-17s %s %5.1f%% left | pace %5.1f%% (%+6.1f%%) | %s"
    label
    (renderBar 30 remFrac paceFrac)
    (remFrac * 100)
    (paceFrac * 100)
    (headroom * 100)
    resetText
  where
    remFrac :: Double
    remFrac = clamp01 (realToFrac (remaining u))

    rawToReset :: NominalDiffTime
    rawToReset = diffUTCTime (reset u) now

    toReset :: NominalDiffTime
    toReset = max 0 (min window rawToReset)

    paceFrac :: Double
    paceFrac
      | window <= 0 = 0
      | otherwise = clamp01 (realToFrac (toReset / window))

    headroom :: Double
    headroom = remFrac - paceFrac

    resetText :: String
    resetText
      | rawToReset <= 0 = "reset"
      | otherwise = "resets in " ++ formatDuration toReset

formatUsageTable :: UTCTime -> UsageTable -> String
formatUsageTable now table =
  unlines
    [ formatUsage now fiveHourWindow "Gemini 5h" (fiveHour table),
      formatUsage now weeklyWindow "Gemini Weekly" (weekly table),
      formatUsage now fiveHourWindow "Claude/GPT 5h" (claudeFiveHour table),
      formatUsage now weeklyWindow "Claude/GPT Weekly" (claudeWeekly table)
    ]
