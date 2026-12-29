//=============================================================================
// RatMessageV3. Centre-screen announcements for the rat transformation.
//=============================================================================
class RatMessageV3 extends CriticalEventPlus;

var localized string Messages[8];

static function string GetString(
	optional int Switch,
	optional PlayerReplicationInfo RelatedPRI_1,
	optional PlayerReplicationInfo RelatedPRI_2,
	optional Object OptionalObject
	)
{
	if ( (Switch < 0) || (Switch > 7) )
		return "";
	return Default.Messages[Switch];
}

defaultproperties
{
	Messages(0)="You are a MOUSE. Tiny, quiet and hard to hit."
	Messages(1)="You are a RAT."
	Messages(2)="You are growing. Every frag makes you bigger."
	Messages(3)="You are a BEHEMOTH RAT!"
	Messages(4)="You are human again."
	Messages(5)="Not enough room to stand up here!"
	Messages(6)="Your body is still changing. Wait a moment."
	bBeep=False
	DrawColor=(R=255,G=200,B=90)
}
