//=============================================================================
// RatCamV3.
//
// Forced third-person camera for a rat. The player's ViewTarget is set to
// this actor and bBehindView is on, so the engine pulls the camera back
// from here along the player's view direction (up to 150 units, stopping at
// walls). This actor sits where that pull-back puts the camera at the right
// distance for the rat's current size, low behind the rat as in the
// reference screenshot, and never inside walls or the floor.
//=============================================================================
class RatCamV3 extends Actor;

var RatMorphV3 Morph;
var float CamDistance, CamMinDistance, CamPivotHeight, MeshFootOffset;

const EngineBehindDist = 150.0;   // PlayerPawn.CalcBehindView(.., 180) minus its 30 unit margin

replication
{
	reliable if ( Role == ROLE_Authority )
		Morph, CamDistance, CamMinDistance, CamPivotHeight, MeshFootOffset;
}

function SetCamParams(float Dist, float MinDist, float PivotHeight, float FootOffset)
{
	CamDistance = Dist;
	CamMinDistance = MinDist;
	CamPivotHeight = PivotHeight;
	MeshFootOffset = FootOffset;
}

simulated function Tick(float DeltaTime)
{
	local PlayerPawn P;

	P = PlayerPawn(Owner);
	if ( P == None )
		return;
	// The server needs it for network relevancy, the owner for the view.
	if ( (Role == ROLE_Authority) || (P.Role == ROLE_AutonomousProxy) )
		UpdateCamera();
}

simulated function UpdateCamera()
{
	local PlayerPawn P;
	local vector Pivot, Dir, HitLocation, HitNormal;
	local float S, Want, Offset, Room;

	P = PlayerPawn(Owner);
	if ( P == None )
		return;

	S = FMax(P.DrawScale, 0.1);
	// Look-at point: a little above the rat's back.
	Pivot = P.Location;
	Pivot.Z += CamPivotHeight * S - P.CollisionHeight;

	Want = FMax(CamMinDistance, CamDistance * S);

	// The engine will pull the camera back EngineBehindDist from this actor,
	// so place it (EngineBehindDist - Want) ahead of the pivot (or behind it,
	// for big rats), but never through a wall.
	Offset = EngineBehindDist - Want;
	Dir = vector(P.ViewRotation);
	if ( Offset < 0 )
	{
		Dir = -Dir;
		Offset = -Offset;
	}
	Room = Offset;
	if ( Trace(HitLocation, HitNormal, Pivot + Dir * (Offset + 16), Pivot, false) != None )
		Room = FMax(0, VSize(HitLocation - Pivot) - 16);

	SetLocation(Pivot + Dir * Room);
	SetRotation(P.ViewRotation);
}

defaultproperties
{
	CamDistance=110.000000
	CamMinDistance=45.000000
	CamPivotHeight=24.000000
	MeshFootOffset=36.000000
	DrawType=DT_None
	bHidden=False
	bAlwaysRelevant=True
	RemoteRole=ROLE_SimulatedProxy
	NetPriority=2.000000
	bCollideActors=False
	bCollideWorld=False
	bBlockActors=False
	bBlockPlayers=False
	Physics=PHYS_None
	bGameRelevant=True
}
