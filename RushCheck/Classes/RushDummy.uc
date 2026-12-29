class RushDummy extends Pawn;

// Isolate weapon math from game mode armor, spawn immunity and difficulty.
function TakeDamage(int Damage, Pawn InstigatedBy, vector HitLocation, vector Momentum, name DamageType)
{
    Health -= Damage;
}

defaultproperties
{
    bIsPlayer=True
    bGameRelevant=True
    bCollideWorld=False
    bCollideActors=False
    bBlockPlayers=False
    bBlockActors=False
    bHidden=True
    Health=1000
    RemoteRole=ROLE_None
}
