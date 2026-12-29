// One local HUD link survives repeated transformations.
class RatPanel extends Mutator;
var RatMorphV3 Subject;

simulated function Label(Canvas C,float X,float Y,string S)
{
    C.DrawColor.R = 0;
    C.DrawColor.G = 0;
    C.DrawColor.B = 0;
    C.SetPos(X+1,Y+1);
    C.DrawText(S,false);
    C.DrawColor.R = 255;
    C.DrawColor.G = 202;
    C.DrawColor.B = 82;
    if (Subject.RageSeconds > 0)
    {
        C.DrawColor.G = 80;
        C.DrawColor.B = 45;
    }
    C.SetPos(X,Y);
    C.DrawText(S,false);
}

simulated function PostRender(Canvas C)
{
    local font F;
    local color Ink;
    local byte PrevStyle;
    local bool Center;
    local float X,Y,W,H;
    local string Meter,Leap;
    if (NextHUDMutator != None)
        NextHUDMutator.PostRender(C);
    if (C == None || C.Viewport == None || C.Viewport.Actor != Owner ||
        Subject == None || Subject.bDead || Subject.bDeleteMe || Subject.Owner != Owner)
        return;
    F = C.Font;
    Ink = C.DrawColor;
    PrevStyle = C.Style;
    Center = C.bCenter;
    X = C.CurX;
    Y = C.CurY;
    C.Font = C.SmallFont;
    if (ChallengeHUD(C.Viewport.Actor.myHUD) != None &&
        ChallengeHUD(C.Viewport.Actor.myHUD).MyFonts != None)
        C.Font = ChallengeHUD(C.Viewport.Actor.myHUD).MyFonts.GetSmallFont(C.ClipX);
    C.bCenter = false;
    C.Style = ERenderStyle.STY_Normal;
    C.StrLen("M",W,H);
    H += 3;
    Meter = "RUSH  " $ Subject.RushCharge $ "/5";
    if (Subject.RushCharge >= 2)
        Meter = Meter @ " SWEEP READY";
    if (Subject.RageSeconds > 0)
        Meter = "FRENZY  " $ Subject.RageSeconds $ "s";
    Leap = "Pounce ready";
    if (Subject.LeapSeconds > 0)
        Leap = "Pounce recovering";
    if (Subject.RushCombo == 2)
        Leap = Leap @ "/ CRUSHER";
    else
        Leap = Leap @ "/ Chain" @ Subject.RushCombo;
    Label(C,C.ClipX*0.04,C.ClipY*0.66,Meter);
    Label(C,C.ClipX*0.04,C.ClipY*0.66+H,Leap);
    Label(C,C.ClipX*0.04,C.ClipY*0.66+2*H,Subject.ScentText);
    C.Style = PrevStyle;
    C.Font = F;
    C.DrawColor = Ink;
    C.bCenter = Center;
    C.SetPos(X,Y);
}

defaultproperties
{
    bHidden=True
    RemoteRole=ROLE_None
    bGameRelevant=True
}
