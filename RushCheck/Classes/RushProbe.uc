// Test-only mutator for a disposable dedicated server. Never shipped.
class RushProbe extends Mutator;

function PostBeginPlay()
{
    Super.PostBeginPlay();
    SetTimer(1,true);
}

function Timer()
{
    local Pawn P, Q, It;
    local RatBiteV3 W;
    local Weapon Old;
    local float NormalDelay;

    for (It=Level.PawnList; It!=None; It=It.NextPawn)
        if (Bot(It) != None && It.Health > 0 && It.PlayerReplicationInfo != None)
        {
            if (P == None)
                P = It;
            else
                Q = It;
        }
    if (Q == None)
    {
        if (DeathMatchPlus(Level.Game).NumBots < 3)
            DeathMatchPlus(Level.Game).AddBot();
        return;
    }
    SetTimer(0,false);
    W = Spawn(class'RatBiteV3',P,,P.Location);
    if (W == None)
        return;
    W.bHeldItem = true;
    Q.Health = 150;
    Old = P.Weapon;
    P.Weapon = W;
    NormalDelay = W.AttackDelay(false);
    if (!W.CanHunt(P,Q) || W.CanHunt(P,P))
        return;
    W.RewardHit(P,Q,true,false);
    if (W.Charges != 2 || W.ChainHits != 1)
        return;
    W.TailSweep(P);
    if (W.Charges != 0 || W.SweepReady <= Level.TimeSeconds || Q.Health <= 0)
        return;
    W.RewardHit(P,Q,false,false);
    W.RewardHit(P,Q,true,true);
    if (W.ChainHits != 0 || W.Charges != 3)
        return;
    W.TailSweep(P);
    if (W.Charges != 3)
        return;
    W.RewardHit(P,Q,true,false);
    if (!W.InRage() || W.Charges != 0 || W.AttackDelay(false) >= NormalDelay)
        return;
    W.RewardHit(P,Q,false,false);
    if (W.Charges != 0)
        return;
    P.Weapon = Old;
    W.Destroy();
    Log("RushProbe passed target, charge, sweep, cooldown, chain and frenzy checks");
}
