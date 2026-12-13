# Database management

The pool database is SQL Server/Azure SQL. The current database is `QVNEADarts`,
and its objects are in the `pool_2026` schema. Connect using the saved
`QVNEA Database` profile; do not put credentials or connection strings in this
repository.

## Schema and deployment

- [`../database/schema.sql`](../database/schema.sql) is the baseline schema for a
  new database. It creates five tables, four views, and three stored procedures.
  It does not seed tournament, player, participant, match, or prediction data.
- Run the full script in the target database with SQL Server Management Studio
  or Azure Data Studio. It contains `GO` batch separators and uses `CREATE OR
  ALTER`, so use SQL Server 2016 SP1 or newer (or Azure SQL).
- The table creation blocks skip tables that already exist. The script is
  therefore not a schema migration: editing a column in it will not update an
  existing table. For changes to an existing database, create a reviewed,
  forward-only SQL migration under `database/migrations/`, apply it to the
  database, and keep the baseline schema in sync for fresh installs.
- Before applying a migration, confirm the active server and database, review
  the SQL, and take or verify a restorable backup. Do not commit credentials,
  exported data, or production backups.

## Main objects

| Object | Purpose |
| --- | --- |
| `Tournament` | Tournament name and year |
| `DartsPlayer` | Player roster |
| `PoolParticipant` | People entering predictions |
| `TournamentMatch` | Match schedule, bracket links, dates, and actual results |
| `Prediction` | One participant's predicted winner per match |
| `vwPredictions` | Predictions, results, points, and whether each pick is still valid |
| `vwTournamentMatches` | Fixture schedule and results with player names |
| `vwParticipantPoints` | Earned, still-available, and potential points |
| `vwLeaderboard` | Ranked participant scores |
| `AddPoolParticipant` | Adds a pool participant |
| `SetPrediction` | Inserts or updates a participant's pick |
| `SetMatchWinner` | Records a winner and advances them into the next match |

Use the procedures to change predictions and results rather than writing
directly to those tables. `SetMatchWinner` requires the winner to be one of the
match's current players.

In `vwPredictions`, `Points` is the round value for a correct result, `0` for an
incorrect result or an eliminated pick, and `NULL` while the match is pending
and the predicted player remains alive. `IsValid` becomes false once the
predicted player loses in that round or an earlier round.

## Common operations

View the leaderboard:

```sql
SELECT PoolRank, DisplayName, EarnedPoints, AvailablePoints, PotentialPoints
FROM pool_2026.vwLeaderboard
ORDER BY PoolRank;
```

`vwTournamentMatches` shows readable fixture and result columns. To get the IDs
required by `SetMatchWinner`, query the match table and join its player rows:

```sql
SELECT tm.TournamentMatchId,
       tm.RoundNumber,
       tm.MatchNumber,
       tm.Player1Id,
       player1.DisplayName AS Player1,
       tm.Player2Id,
       player2.DisplayName AS Player2,
       tm.ActualWinnerId,
       winner.DisplayName AS ActualWinner
FROM pool_2026.TournamentMatch AS tm
JOIN pool_2026.Tournament AS t
    ON t.TournamentId = tm.TournamentId
LEFT JOIN pool_2026.DartsPlayer AS player1
    ON player1.DartsPlayerId = tm.Player1Id
LEFT JOIN pool_2026.DartsPlayer AS player2
    ON player2.DartsPlayerId = tm.Player2Id
LEFT JOIN pool_2026.DartsPlayer AS winner
    ON winner.DartsPlayerId = tm.ActualWinnerId
WHERE t.TournamentYear = 2026
ORDER BY tm.RoundNumber, tm.MatchNumber;
```

Then record its result using the IDs from that match and `DartsPlayer`:

```sql
DECLARE @TournamentMatchId int = 123; -- Replace with the match ID.
DECLARE @WinnerPlayerId int = 456;    -- Replace with the winner's player ID.

EXEC pool_2026.SetMatchWinner
    @TournamentMatchId = @TournamentMatchId,
    @WinnerPlayerId = @WinnerPlayerId;
```

Add a participant:

```sql
EXEC pool_2026.AddPoolParticipant @DisplayName = N'Participant name';
```

To enter or change a prediction, look up the participant, match, and player IDs,
then call `SetPrediction`:

```sql
DECLARE @PoolParticipantId int = 123; -- Replace with the participant ID.
DECLARE @TournamentMatchId int = 456; -- Replace with the match ID.
DECLARE @PredictedPlayerId int = 789; -- Replace with the predicted player's ID.

EXEC pool_2026.SetPrediction
    @PoolParticipantId = @PoolParticipantId,
    @TournamentMatchId = @TournamentMatchId,
    @PredictedPlayerId = @PredictedPlayerId;
```

After changes, verify the affected row in `vwTournamentMatches` or
`vwPredictions` and check `vwLeaderboard`. Correcting an earlier-round result
can affect later bracket entrants, so review the downstream matches as well.
