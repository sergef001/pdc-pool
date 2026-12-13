/*
    Database schema for the PDC World Darts Championship pool.
    Run this script in the target database. It creates the pool_2026 objects;
    tournament and participant data are intentionally not included.
*/

IF SCHEMA_ID(N'pool_2026') IS NULL
    EXEC(N'CREATE SCHEMA [pool_2026]');
GO

IF OBJECT_ID(N'pool_2026.DartsPlayer', N'U') IS NULL
BEGIN
    CREATE TABLE [pool_2026].[DartsPlayer]
    (
        [DartsPlayerId] int IDENTITY(1,1) NOT NULL,
        [DisplayName] nvarchar(200) NOT NULL,
        CONSTRAINT [PK_DartsPlayer] PRIMARY KEY CLUSTERED ([DartsPlayerId]),
        CONSTRAINT [UQ_DartsPlayer_DisplayName] UNIQUE NONCLUSTERED ([DisplayName])
    );
END;
GO

IF OBJECT_ID(N'pool_2026.Tournament', N'U') IS NULL
BEGIN
    CREATE TABLE [pool_2026].[Tournament]
    (
        [TournamentId] int IDENTITY(1,1) NOT NULL,
        [TournamentName] nvarchar(200) NOT NULL,
        [TournamentYear] int NOT NULL,
        [CreatedAt] datetime2(7) NOT NULL
            CONSTRAINT [DF_Tournament_CreatedAt] DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT [PK_Tournament] PRIMARY KEY CLUSTERED ([TournamentId]),
        CONSTRAINT [UQ_Tournament_Year] UNIQUE NONCLUSTERED ([TournamentYear])
    );
END;
GO

IF OBJECT_ID(N'pool_2026.PoolParticipant', N'U') IS NULL
BEGIN
    CREATE TABLE [pool_2026].[PoolParticipant]
    (
        [PoolParticipantId] int IDENTITY(1,1) NOT NULL,
        [DisplayName] nvarchar(200) NOT NULL,
        [IsOwner] bit NOT NULL
            CONSTRAINT [DF_PoolParticipant_IsOwner] DEFAULT ((0)),
        [CreatedAt] datetime2(7) NOT NULL
            CONSTRAINT [DF_PoolParticipant_CreatedAt] DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT [PK_PoolParticipant] PRIMARY KEY CLUSTERED ([PoolParticipantId]),
        CONSTRAINT [UQ_PoolParticipant_DisplayName] UNIQUE NONCLUSTERED ([DisplayName])
    );
END;
GO

IF OBJECT_ID(N'pool_2026.TournamentMatch', N'U') IS NULL
BEGIN
    CREATE TABLE [pool_2026].[TournamentMatch]
    (
        [TournamentMatchId] int IDENTITY(1,1) NOT NULL,
        [TournamentId] int NOT NULL,
        [RoundNumber] tinyint NOT NULL,
        [MatchNumber] int NOT NULL,
        [Player1Id] int NULL,
        [Player2Id] int NULL,
        [Player1SourceMatchId] int NULL,
        [Player2SourceMatchId] int NULL,
        [ActualWinnerId] int NULL,
        [ResultUpdatedAt] datetime2(7) NULL,
        [ScheduledDate] date NULL,
        CONSTRAINT [PK_TournamentMatch] PRIMARY KEY CLUSTERED ([TournamentMatchId]),
        CONSTRAINT [UQ_TournamentMatch_Round_Number]
            UNIQUE NONCLUSTERED ([TournamentId], [RoundNumber], [MatchNumber]),
        CONSTRAINT [CK_TournamentMatch_Round]
            CHECK ([RoundNumber] >= (1) AND [RoundNumber] <= (7)),
        CONSTRAINT [FK_TournamentMatch_Tournament]
            FOREIGN KEY ([TournamentId]) REFERENCES [pool_2026].[Tournament] ([TournamentId]),
        CONSTRAINT [FK_TournamentMatch_Player1]
            FOREIGN KEY ([Player1Id]) REFERENCES [pool_2026].[DartsPlayer] ([DartsPlayerId]),
        CONSTRAINT [FK_TournamentMatch_Player2]
            FOREIGN KEY ([Player2Id]) REFERENCES [pool_2026].[DartsPlayer] ([DartsPlayerId]),
        CONSTRAINT [FK_TournamentMatch_Player1Source]
            FOREIGN KEY ([Player1SourceMatchId]) REFERENCES [pool_2026].[TournamentMatch] ([TournamentMatchId]),
        CONSTRAINT [FK_TournamentMatch_Player2Source]
            FOREIGN KEY ([Player2SourceMatchId]) REFERENCES [pool_2026].[TournamentMatch] ([TournamentMatchId]),
        CONSTRAINT [FK_TournamentMatch_Winner]
            FOREIGN KEY ([ActualWinnerId]) REFERENCES [pool_2026].[DartsPlayer] ([DartsPlayerId])
    );
END;
GO

IF OBJECT_ID(N'pool_2026.Prediction', N'U') IS NULL
BEGIN
    CREATE TABLE [pool_2026].[Prediction]
    (
        [PredictionId] int IDENTITY(1,1) NOT NULL,
        [PoolParticipantId] int NOT NULL,
        [TournamentMatchId] int NOT NULL,
        [PredictedPlayerId] int NOT NULL,
        [CreatedAt] datetime2(7) NOT NULL
            CONSTRAINT [DF_Prediction_CreatedAt] DEFAULT (SYSUTCDATETIME()),
        CONSTRAINT [PK_Prediction] PRIMARY KEY CLUSTERED ([PredictionId]),
        CONSTRAINT [UQ_Prediction_Participant_Match]
            UNIQUE NONCLUSTERED ([PoolParticipantId], [TournamentMatchId]),
        CONSTRAINT [FK_Prediction_Participant]
            FOREIGN KEY ([PoolParticipantId]) REFERENCES [pool_2026].[PoolParticipant] ([PoolParticipantId]),
        CONSTRAINT [FK_Prediction_Match]
            FOREIGN KEY ([TournamentMatchId]) REFERENCES [pool_2026].[TournamentMatch] ([TournamentMatchId]),
        CONSTRAINT [FK_Prediction_Player]
            FOREIGN KEY ([PredictedPlayerId]) REFERENCES [pool_2026].[DartsPlayer] ([DartsPlayerId])
    );
END;
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER VIEW [pool_2026].[vwParticipantPoints]
AS
WITH earned AS
(
    SELECT pp.PoolParticipantId, SUM(CAST(tm.RoundNumber AS int)) AS EarnedPoints
    FROM [pool_2026].[PoolParticipant] pp
    LEFT JOIN [pool_2026].[Prediction] pr
        ON pr.PoolParticipantId = pp.PoolParticipantId
    LEFT JOIN [pool_2026].[TournamentMatch] tm
        ON tm.TournamentMatchId = pr.TournamentMatchId
    WHERE pr.PredictionId IS NULL
       OR tm.ActualWinnerId = pr.PredictedPlayerId
    GROUP BY pp.PoolParticipantId
),
available AS
(
    SELECT pp.PoolParticipantId,
           SUM(CASE WHEN pr.PredictionId IS NULL THEN 0 ELSE tm.RoundNumber END) AS AvailablePoints
    FROM [pool_2026].[PoolParticipant] pp
    LEFT JOIN [pool_2026].[Prediction] pr
        ON pr.PoolParticipantId = pp.PoolParticipantId
    LEFT JOIN [pool_2026].[TournamentMatch] tm
        ON tm.TournamentMatchId = pr.TournamentMatchId
    WHERE tm.ActualWinnerId IS NULL
      AND NOT EXISTS
      (
          SELECT 1
          FROM [pool_2026].[TournamentMatch] actual
          WHERE actual.ActualWinnerId IS NOT NULL
            AND actual.ActualWinnerId <> pr.PredictedPlayerId
            AND (actual.Player1Id = pr.PredictedPlayerId
                 OR actual.Player2Id = pr.PredictedPlayerId)
      )
    GROUP BY pp.PoolParticipantId
)
SELECT pp.PoolParticipantId,
       pp.DisplayName,
       ISNULL(e.EarnedPoints, 0) AS EarnedPoints,
       ISNULL(a.AvailablePoints, 0) AS AvailablePoints,
       ISNULL(e.EarnedPoints, 0) + ISNULL(a.AvailablePoints, 0) AS PotentialPoints
FROM [pool_2026].[PoolParticipant] pp
LEFT JOIN earned e
    ON e.PoolParticipantId = pp.PoolParticipantId
LEFT JOIN available a
    ON a.PoolParticipantId = pp.PoolParticipantId;
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER VIEW [pool_2026].[vwLeaderboard]
AS
SELECT PoolParticipantId,
       DisplayName,
       EarnedPoints,
       AvailablePoints,
       PotentialPoints,
       ROW_NUMBER() OVER
       (
           ORDER BY EarnedPoints DESC, PotentialPoints DESC, DisplayName ASC
       ) AS PoolRank
FROM [pool_2026].[vwParticipantPoints];
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER VIEW [pool_2026].[vwPredictions]
AS
SELECT pp.DisplayName AS ParticipantName,
       tm.RoundNumber,
       predicted.DisplayName AS PredictedWinner,
       actual.DisplayName AS ActualWinner,
       CASE
           WHEN tm.ActualWinnerId IS NOT NULL THEN
               CASE WHEN tm.ActualWinnerId = pr.PredictedPlayerId
                    THEN CAST(tm.RoundNumber AS int)
                    ELSE 0
               END
           WHEN EXISTS
           (
               SELECT 1
               FROM [pool_2026].[TournamentMatch] AS eliminated
               WHERE eliminated.ActualWinnerId IS NOT NULL
                 AND eliminated.ActualWinnerId <> pr.PredictedPlayerId
                 AND eliminated.RoundNumber < tm.RoundNumber
                 AND (eliminated.Player1Id = pr.PredictedPlayerId
                      OR eliminated.Player2Id = pr.PredictedPlayerId)
           ) THEN 0
           ELSE CAST(NULL AS int)
       END AS Points,
       CASE
           WHEN EXISTS
           (
               SELECT 1
               FROM [pool_2026].[TournamentMatch] AS eliminated
               WHERE eliminated.ActualWinnerId IS NOT NULL
                 AND eliminated.ActualWinnerId <> pr.PredictedPlayerId
                 AND eliminated.RoundNumber <= tm.RoundNumber
                 AND (eliminated.Player1Id = pr.PredictedPlayerId
                      OR eliminated.Player2Id = pr.PredictedPlayerId)
           ) THEN CAST(0 AS bit)
           ELSE CAST(1 AS bit)
       END AS IsValid
FROM [pool_2026].[Prediction] AS pr
JOIN [pool_2026].[PoolParticipant] AS pp
    ON pp.PoolParticipantId = pr.PoolParticipantId
JOIN [pool_2026].[TournamentMatch] AS tm
    ON tm.TournamentMatchId = pr.TournamentMatchId
JOIN [pool_2026].[Tournament] AS t
    ON t.TournamentId = tm.TournamentId
JOIN [pool_2026].[DartsPlayer] AS predicted
    ON predicted.DartsPlayerId = pr.PredictedPlayerId
LEFT JOIN [pool_2026].[DartsPlayer] AS actual
    ON actual.DartsPlayerId = tm.ActualWinnerId;
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER VIEW [pool_2026].[vwTournamentMatches]
AS
SELECT tm.RoundNumber,
       tm.ScheduledDate,
       player1.DisplayName AS Player1,
       player2.DisplayName AS Player2,
       winner.DisplayName AS ActualWinner,
       tm.ResultUpdatedAt
FROM [pool_2026].[TournamentMatch] AS tm
JOIN [pool_2026].[Tournament] AS t
    ON t.TournamentId = tm.TournamentId
LEFT JOIN [pool_2026].[DartsPlayer] AS player1
    ON player1.DartsPlayerId = tm.Player1Id
LEFT JOIN [pool_2026].[DartsPlayer] AS player2
    ON player2.DartsPlayerId = tm.Player2Id
LEFT JOIN [pool_2026].[TournamentMatch] AS source1
    ON source1.TournamentMatchId = tm.Player1SourceMatchId
LEFT JOIN [pool_2026].[TournamentMatch] AS source2
    ON source2.TournamentMatchId = tm.Player2SourceMatchId
LEFT JOIN [pool_2026].[DartsPlayer] AS winner
    ON winner.DartsPlayerId = tm.ActualWinnerId;
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [pool_2026].[AddPoolParticipant]
    @DisplayName nvarchar(200)
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS
    (
        SELECT 1
        FROM [pool_2026].[PoolParticipant]
        WHERE DisplayName = @DisplayName
    )
        THROW 50010, 'Pool participant already exists.', 1;

    INSERT INTO [pool_2026].[PoolParticipant] (DisplayName, IsOwner)
    VALUES (@DisplayName, 0);

    SELECT PoolParticipantId, DisplayName
    FROM [pool_2026].[PoolParticipant]
    WHERE DisplayName = @DisplayName;
END;
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [pool_2026].[SetPrediction]
    @PoolParticipantId int,
    @TournamentMatchId int,
    @PredictedPlayerId int
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS
    (
        SELECT 1
        FROM [pool_2026].[PoolParticipant]
        WHERE PoolParticipantId = @PoolParticipantId
    )
        THROW 50011, 'Pool participant does not exist.', 1;

    IF NOT EXISTS
    (
        SELECT 1
        FROM [pool_2026].[TournamentMatch]
        WHERE TournamentMatchId = @TournamentMatchId
    )
        THROW 50012, 'Tournament match does not exist.', 1;

    IF NOT EXISTS
    (
        SELECT 1
        FROM [pool_2026].[DartsPlayer]
        WHERE DartsPlayerId = @PredictedPlayerId
    )
        THROW 50013, 'Darts player does not exist.', 1;

    MERGE [pool_2026].[Prediction] AS target
    USING
    (
        SELECT @PoolParticipantId AS PoolParticipantId,
               @TournamentMatchId AS TournamentMatchId,
               @PredictedPlayerId AS PredictedPlayerId
    ) AS source
    ON target.PoolParticipantId = source.PoolParticipantId
       AND target.TournamentMatchId = source.TournamentMatchId
    WHEN MATCHED THEN
        UPDATE SET PredictedPlayerId = source.PredictedPlayerId
    WHEN NOT MATCHED THEN
        INSERT (PoolParticipantId, TournamentMatchId, PredictedPlayerId)
        VALUES (source.PoolParticipantId, source.TournamentMatchId, source.PredictedPlayerId);
END;
GO

SET ANSI_NULLS ON;
GO
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE [pool_2026].[SetMatchWinner]
    @TournamentMatchId int,
    @WinnerPlayerId int
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Player1Id int, @Player2Id int;

    SELECT @Player1Id = Player1Id,
           @Player2Id = Player2Id
    FROM [pool_2026].[TournamentMatch]
    WHERE TournamentMatchId = @TournamentMatchId;

    IF @Player1Id IS NULL AND @Player2Id IS NULL
        THROW 50020, 'The match participants are not determined yet.', 1;

    IF @WinnerPlayerId <> @Player1Id AND @WinnerPlayerId <> @Player2Id
        THROW 50021, 'Winner must be one of the match participants.', 1;

    UPDATE [pool_2026].[TournamentMatch]
    SET ActualWinnerId = @WinnerPlayerId,
        ResultUpdatedAt = SYSUTCDATETIME()
    WHERE TournamentMatchId = @TournamentMatchId;

    UPDATE tm
    SET Player1Id = CASE
                        WHEN tm.Player1SourceMatchId = @TournamentMatchId THEN @WinnerPlayerId
                        ELSE tm.Player1Id
                    END,
        Player2Id = CASE
                        WHEN tm.Player2SourceMatchId = @TournamentMatchId THEN @WinnerPlayerId
                        ELSE tm.Player2Id
                    END
    FROM [pool_2026].[TournamentMatch] tm
    WHERE tm.Player1SourceMatchId = @TournamentMatchId
       OR tm.Player2SourceMatchId = @TournamentMatchId;
END;
GO
