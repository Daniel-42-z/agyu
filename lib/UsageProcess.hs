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

import Data.Aeson (FromJSON (..), Object, Value (Object), withObject, (.:), (.:?))
import Data.Aeson.Types (Parser)
import Data.Map.Strict (Map)
import Data.Map.Strict qualified as Map
import Data.Time (NominalDiffTime, UTCTime, diffUTCTime)
import Text.Printf (printf)

data Usage = Usage
  { remaining :: Float,
    reset :: Maybe UTCTime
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
      <*> o .:? "reset_time"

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

renderBar :: Int -> Double -> Maybe Double -> String
renderBar width remFrac mPaceFrac =
  "[" ++ [charAt i | i <- [0 .. width - 1]] ++ "]"
  where
    remIdx :: Int
    remIdx = round (clamp01 remFrac * fromIntegral width)

    mPaceIdx :: Maybe Int
    mPaceIdx =
      fmap
        (\p -> min (width - 1) (max 0 (round (clamp01 p * fromIntegral (width - 1)))))
        mPaceFrac

    charAt :: Int -> Char
    charAt i
      | Just i == mPaceIdx = '│'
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
    "%-17s %s %5.1f%% left\n%s%s"
    label
    (renderBar 30 remFrac mPaceFrac)
    (remFrac * 100)
    (replicate 18 ' ')
    detailText
  where
    remFrac :: Double
    remFrac = clamp01 (realToFrac (remaining u))

    mToReset :: Maybe NominalDiffTime
    mToReset = do
      r <- reset u
      let raw = diffUTCTime r now
      if raw <= 0
        then Nothing
        else Just (min window raw)

    mPaceFrac :: Maybe Double
    mPaceFrac
      | window <= 0 = Nothing
      | otherwise = (\toReset -> clamp01 (realToFrac (toReset / window))) <$> mToReset

    detailText :: String
    detailText = case mPaceFrac of
      Nothing -> resetText
      Just paceFrac ->
        let headroom = remFrac - paceFrac
         in printf "pace %5.1f%% (%+6.1f%%) | %s" (paceFrac * 100) (headroom * 100) resetText

    resetText :: String
    resetText = case mToReset of
      Nothing -> "reset"
      Just toReset -> "resets in " ++ formatDuration toReset

formatUsageTable :: UTCTime -> UsageTable -> String
formatUsageTable now table =
  unlines
    [ formatUsage now fiveHourWindow "Gemini 5h" (fiveHour table),
      "",
      formatUsage now weeklyWindow "Gemini Weekly" (weekly table),
      "",
      formatUsage now fiveHourWindow "Claude/GPT 5h" (claudeFiveHour table),
      "",
      formatUsage now weeklyWindow "Claude/GPT Weekly" (claudeWeekly table)
    ]
