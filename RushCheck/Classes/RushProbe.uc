// Test-only mutator for a disposable dedicated server. Never shipped.
class RushProbe extends Mutator;

function PostBeginPlay()
{
    local RushDummy P, Q;
    local RatBiteV3 W;
    local NavigationPoint N;
    local string Result;
    Super.PostBeginPlay();
    foreach AllActors(class'PlayerStart',N)
        break;
    if (N == None)
    {
        Log("RushProbe missing start");
        return;
    }
    P = Spawn(class'RushDummy',,,N.Location);
    Q = Spawn(class'RushDummy',,,N.Location);
    W = Spawn(class'RatBiteV3',P,,N.Location);
    Result = CheckHunt(P,Q,W);
    Log("RushProbe" @ Result);
    if (W != None)
        W.Destroy();
    if (P != None)
        P.Destroy();
    if (Q != None)
        Q.Destroy();
}

function string CheckHunt(Pawn P, Pawn Q, RatBiteV3 W)
{
    local float NormalDelay;
    local int Before;
    if (P == None || Q == None || W == None)
        return "spawn failure";
    W.bHeldItem = true;
    P.Weapon = W;
    P.DrawScale = 1;
    NormalDelay = W.AttackDelay(false);
    if (!W.CanHunt(P,Q) || W.CanHunt(P,P))
        return "target filter failed";
    W.bHunting = true;
    W.TryStrike(P,Q,Q.Location,vect(1,0,0),true);
    if (W.Charges != 2 || W.ChainHits != 1 || W.bHunting)
        return "pounce failed";
    W.TailSweep(P);
    if (W.Charges != 0 || W.SweepReady <= Level.TimeSeconds)
        return "sweep failed";
    W.TryStrike(P,Q,Q.Location,vect(1,0,0),false);
    Before = Q.Health;
    W.TryStrike(P,Q,Q.Location,vect(1,0,0),true);
    if (W.ChainHits != 0 || W.Charges != 3 || Before-Q.Health != 67)
        return "crusher failed";
    W.TailSweep(P);
    if (W.Charges != 3)
        return "cooldown failed";
    W.TryStrike(P,Q,Q.Location,vect(1,0,0),true);
    if (!W.InRage() || W.Charges != 0 || W.AttackDelay(false) >= NormalDelay)
        return "frenzy failed";
    P.Health = 90;
    Q.Health = 1;
    W.TryStrike(P,Q,Q.Location,vect(1,0,0),false);
    if (W.Charges != 0 || P.Health != 100 || W.Hunts != 1)
        return "feast failed";
    return "passed target, pounce, sweep, cooldown, crusher, frenzy and healing";
}
