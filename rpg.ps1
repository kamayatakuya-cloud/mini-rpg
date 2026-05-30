# DUNGEON QUEST REMASTERED - Visual Terminal RPG
# Controls: W/A/S/D or Arrow Keys = Move | I = Stats | Q = Quit

# Enable ANSI/VT color on Windows 10+
try {
    Add-Type -Name "DQVT" -Namespace "DQ" -MemberDefinition @"
[System.Runtime.InteropServices.DllImport("kernel32.dll")]
public static extern IntPtr GetStdHandle(int n);
[System.Runtime.InteropServices.DllImport("kernel32.dll")]
public static extern bool GetConsoleMode(IntPtr h, out uint m);
[System.Runtime.InteropServices.DllImport("kernel32.dll")]
public static extern bool SetConsoleMode(IntPtr h, uint m);
"@ -ErrorAction SilentlyContinue
} catch {}
try {
    $h = [DQ.DQVT]::GetStdHandle(-11)
    [uint32]$cm = 0
    [DQ.DQVT]::GetConsoleMode($h, [ref]$cm) | Out-Null
    [DQ.DQVT]::SetConsoleMode($h, $cm -bor 4) | Out-Null
} catch {}

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::CursorVisible = $false
$HOST.UI.RawUI.WindowTitle = "DUNGEON QUEST REMASTERED"

$E = [char]27
$R  = "$E[0m";  $DG = "$E[90m"; $GR = "$E[37m"
$BY = "$E[93m"; $BR = "$E[91m"; $YL = "$E[33m"
$BG = "$E[92m"; $BC = "$E[96m"; $WH = "$E[97m"
$BL = "$E[94m"; $MA = "$E[95m"; $RE = "$E[31m"
$CY = "$E[36m"

$MW = 52; $MH = 18

# ── State ─────────────────────────────────────────────────────
$script:P     = $null
$script:MAP   = $null
$script:MONS  = @()
$script:ITEMS = @()
$script:MSGS  = [System.Collections.Generic.List[string]]::new()
$script:SX = 0; $script:SY = 0

function Msg([string]$t) {
    $script:MSGS.Insert(0, $t)
    if ($script:MSGS.Count -gt 5) { $script:MSGS.RemoveAt(5) }
}
function Roll([int]$d) { Get-Random -Min 1 -Max ($d+1) }

# ── Map Generation ────────────────────────────────────────────
function New-DungeonMap {
    $m = New-Object 'char[,]' $MH,$MW
    for ($y=0;$y -lt $MH;$y++) { for ($x=0;$x -lt $MW;$x++) { $m[$y,$x]='#' } }

    $rooms = [System.Collections.Generic.List[hashtable]]::new()
    $tries = 0
    while ($rooms.Count -lt 7 -and $tries -lt 300) {
        $tries++
        $rw = Get-Random -Min 5 -Max 13
        $rh = Get-Random -Min 3 -Max 7
        $rx = Get-Random -Min 1 -Max ($MW-$rw-1)
        $ry = Get-Random -Min 1 -Max ($MH-$rh-1)
        $ok = $true
        foreach ($r in $rooms) {
            if ($rx -le $r.X2+1 -and $rx+$rw-1 -ge $r.X-1 -and
                $ry -le $r.Y2+1 -and $ry+$rh-1 -ge $r.Y-1) { $ok=$false; break }
        }
        if (-not $ok) { continue }
        for ($yy=$ry;$yy -lt $ry+$rh;$yy++) { for ($xx=$rx;$xx -lt $rx+$rw;$xx++) { $m[$yy,$xx]='.' } }
        $rooms.Add(@{X=$rx;Y=$ry;X2=$rx+$rw-1;Y2=$ry+$rh-1;CX=[int]($rx+$rw/2);CY=[int]($ry+$rh/2)})
    }
    for ($i=0;$i -lt $rooms.Count-1;$i++) {
        $a=$rooms[$i]; $b=$rooms[$i+1]
        $x1=[Math]::Min($a.CX,$b.CX); $x2=[Math]::Max($a.CX,$b.CX)
        for ($xx=$x1;$xx -le $x2;$xx++) { $m[$a.CY,$xx]='.' }
        $y1=[Math]::Min($a.CY,$b.CY); $y2=[Math]::Max($a.CY,$b.CY)
        for ($yy=$y1;$yy -le $y2;$yy++) { $m[$yy,$b.CX]='.' }
    }
    return $m,$rooms
}

# ── Monster Data ──────────────────────────────────────────────
$MT = @(
    @{N="Slime";S="s";HP=8;ATK=3;DEF=0;XP=5;G=2;MF=1
      Art=@("  .---.  ","  (o.o)  ","  \~~~/ ")}
    @{N="Goblin";S="g";HP=12;ATK=5;DEF=1;XP=8;G=4;MF=1
      Art=@("  ^ . ^  ","  (- v -)","  /| |\  ","   | |  ")}
    @{N="Skeleton";S="k";HP=15;ATK=6;DEF=2;XP=12;G=6;MF=2
      Art=@("  .(_).  ","  |o_o|  ","  | | |  "," /|   |\ ")}
    @{N="Troll";S="T";HP=25;ATK=8;DEF=3;XP=18;G=10;MF=3
      Art=@("  /\../\ ","  (O..O) ","  \___/ "," /|   |\ ")}
    @{N="Dark Knight";S="K";HP=35;ATK=11;DEF=5;XP=28;G=15;MF=4
      Art=@(" [#####] "," |o . o| "," |_____| ","/|     |\ ")}
    @{N="Dragon";S="D";HP=50;ATK=15;DEF=7;XP=50;G=30;MF=5
      Art=@("  >V..V< ","  (O)(O) ","  ~~~~~  "," /     \ ")}
)

function Spawn-Monster($type,$floor) {
    $t=@{}; $type.GetEnumerator()|ForEach-Object{$t[$_.Key]=$_.Value}
    $t.HP=[int]($t.HP*(1+($floor-1)*0.3)); $t.MHP=$t.HP
    $t.ATK=[int]($t.ATK*(1+($floor-1)*0.2)); $t.X=0; $t.Y=0
    return $t
}

# ── Floor Setup ───────────────────────────────────────────────
function Enter-Floor([int]$floor) {
    $result=New-DungeonMap; $script:MAP=$result[0]; $rooms=$result[1]
    $script:P.X=$rooms[0].CX; $script:P.Y=$rooms[0].CY
    $lr=$rooms[$rooms.Count-1]
    $script:SX=$lr.CX; $script:SY=$lr.CY
    $script:MAP[$lr.CY,$lr.CX]='>'

    $script:MONS=@()
    $avail=@($MT|Where-Object{$_.MF -le $floor})
    for ($i=0;$i -lt 3+$floor;$i++) {
        $ri=Get-Random -Min 1 -Max $rooms.Count; $r=$rooms[$ri]
        $mon=Spawn-Monster ($avail[(Get-Random -Min 0 -Max $avail.Count)]) $floor
        $mon.X=Get-Random -Min $r.X -Max ($r.X2+1)
        $mon.Y=Get-Random -Min $r.Y -Max ($r.Y2+1)
        $script:MONS+=$mon
    }
    $script:ITEMS=@()
    for ($i=0;$i -lt 4+$floor;$i++) {
        $ri=Get-Random -Min 0 -Max $rooms.Count; $r=$rooms[$ri]
        $tp=if((Get-Random -Min 0 -Max 3) -gt 0){"gold"}else{"potion"}
        $script:ITEMS+=@{X=Get-Random -Min $r.X -Max ($r.X2+1);Y=Get-Random -Min $r.Y -Max ($r.Y2+1)
            T=$tp;V=if($tp -eq "gold"){Get-Random -Min 5 -Max 20}else{1};Alive=$true}
    }
}

# ── Render ────────────────────────────────────────────────────
function HPBar($c,$mx,$l) {
    $f=[Math]::Max(0,[int](($c/$mx)*$l))
    "[" + ("#"*$f) + ("-"*($l-$f)) + "] $c/$mx"
}

function Render {
    [Console]::SetCursorPosition(0,0)
    $p=$script:P
    $sb=[System.Text.StringBuilder]::new(8192)
    $bdr="${BC}+" + ("-"*$MW) + "+${R}"

    $null=$sb.AppendLine($bdr)
    $inf=" $($p.Name) the $($p.Class)  |  Floor $($p.Floor)/5  |  Lv.$($p.Level) "
    $null=$sb.AppendLine("${BC}|${WH}$inf${R}" + (" "*([Math]::Max(0,$MW-$inf.Length))) + "${BC}|${R}")
    $hb=HPBar $p.HP $p.MaxHP 13; $mb=HPBar $p.MP $p.MaxMP 8
    $st=" HP:${BY}$hb${R} MP:${BL}$mb${R} G:${YL}$($p.Gold)${R} Pot:${BG}$($p.Potions)${R} ATK:${MA}$($p.ATK)${R} DEF:${CY}$($p.DEF)${R} "
    $stp=" HP:$hb MP:$mb G:$($p.Gold) Pot:$($p.Potions) ATK:$($p.ATK) DEF:$($p.DEF) "
    $null=$sb.AppendLine("${BC}|${R}$st" + (" "*([Math]::Max(0,$MW-$stp.Length))) + "${BC}|${R}")
    $null=$sb.AppendLine($bdr)

    for ($y=0;$y -lt $MH;$y++) {
        $null=$sb.Append("${BC}|${R}")
        for ($x=0;$x -lt $MW;$x++) {
            $mon=$null
            foreach ($m in $script:MONS) { if($m.HP -gt 0 -and $m.X -eq $x -and $m.Y -eq $y){$mon=$m;break} }
            $itm=$null
            foreach ($i in $script:ITEMS) { if($i.Alive -and $i.X -eq $x -and $i.Y -eq $y){$itm=$i;break} }

            if ($x -eq $p.X -and $y -eq $p.Y) { $null=$sb.Append("${BY}@${R}") }
            elseif ($mon)                       { $null=$sb.Append("${BR}$($mon.S)${R}") }
            elseif ($itm) {
                if ($itm.T -eq "gold") { $null=$sb.Append("${YL}*${R}") }
                else                   { $null=$sb.Append("${BG}!${R}") }
            } else {
                switch ($script:MAP[$y,$x]) {
                    '#' { $null=$sb.Append("${DG}#${R}") }
                    '.' { $null=$sb.Append("${GR}.${R}") }
                    '>' { $null=$sb.Append("${BC}>${R}") }
                    default { $null=$sb.Append(" ") }
                }
            }
        }
        $null=$sb.AppendLine("${BC}|${R}")
    }

    $null=$sb.AppendLine($bdr)
    for ($i=0;$i -lt 4;$i++) {
        if ($i -lt $script:MSGS.Count) {
            $ln=$script:MSGS[$i]
            $pl=" "+($ln -replace "$E\[[0-9;]*m","")
            $null=$sb.AppendLine("${BC}|${R} $ln" + (" "*([Math]::Max(0,$MW-$pl.Length))) + "${BC}|${R}")
        } else {
            $null=$sb.AppendLine("${BC}|${R}" + (" "*$MW) + "${BC}|${R}")
        }
    }
    $ctrl=" [WASD/Arrows] Move  [I] Stats  [Q] Quit  [*]=Gold  [!]=Potion  [>]=Stairs "
    $null=$sb.AppendLine("${BC}|${DG}$ctrl${R}" + (" "*([Math]::Max(0,$MW-$ctrl.Length))) + "${BC}|${R}")
    $null=$sb.AppendLine($bdr)
    [Console]::Write($sb.ToString())
}

# ── Battle ────────────────────────────────────────────────────
function Do-Battle($mon) {
    $last=""; $fled=$false
    while ($script:P.HP -gt 0 -and $mon.HP -gt 0) {
        [Console]::Clear()
        $p=$script:P
        $mColor="Red"
        Write-Host ""
        Write-Host ("  +-- BATTLE: " + $mon.N + " " + ("-"*[Math]::Max(0,34-$mon.N.Length)) + "+") -ForegroundColor Cyan
        Write-Host ""
        foreach ($l in $mon.Art) { Write-Host ("      "+$l) -ForegroundColor Red }
        Write-Host ""
        $mb=HPBar $mon.HP $mon.MHP 22
        Write-Host "  Monster HP : $mb" -ForegroundColor Red
        Write-Host "  ATK: $($mon.ATK)  DEF: $($mon.DEF)" -ForegroundColor DarkRed
        Write-Host ""
        Write-Host ("  " + ("-"*42)) -ForegroundColor DarkGray
        Write-Host ""
        $pb=HPBar $p.HP $p.MaxHP 22
        $mpb=HPBar $p.MP $p.MaxMP 14
        Write-Host "  Your   HP  : $pb" -ForegroundColor Yellow
        Write-Host "  Your   MP  : $mpb" -ForegroundColor Blue
        Write-Host "  ATK: $($p.ATK)  DEF: $($p.DEF)  Potions: $($p.Potions)" -ForegroundColor Gray
        Write-Host ""
        if ($last) { Write-Host "  >> $last" -ForegroundColor White }
        Write-Host ""
        Write-Host "  1. Attack        2. Magic  (3 MP)" -ForegroundColor White
        Write-Host "  3. Use Potion    4. Run Away" -ForegroundColor White
        Write-Host ""
        $act=Read-Host "  Action"

        switch ($act) {
            "1" { $d=[Math]::Max(1,(Roll 6)+$p.ATK-$mon.DEF); $mon.HP-=$d; $last="You strike for $d damage!" }
            "2" {
                if ($p.MP -lt 3) { $last="Not enough MP!"; continue }
                $p.MP-=3; $d=[Math]::Max(2,(Roll 10)+$p.ATK); $mon.HP-=$d
                $last="Magic blast! $d damage!"
            }
            "3" {
                if ($p.Potions -lt 1) { $last="No potions!"; continue }
                $h=(Roll 12)+10; $p.Potions--; $p.HP=[Math]::Min($p.MaxHP,$p.HP+$h)
                $last="Potion! Restored $h HP."
            }
            "4" {
                if ((Roll 2) -eq 1) { $fled=$true; break }
                $last="Couldn't escape!"
            }
            default { continue }
        }
        if ($fled -or $mon.HP -le 0) { break }
        $md=[Math]::Max(1,(Roll 6)+$mon.ATK-$p.DEF); $p.HP-=$md
        $last+="  |  $($mon.N) hits for $md!"
    }

    if ($fled) { Msg "${DG}You fled the battle.${R}"; return "fled" }
    if ($script:P.HP -le 0) { return "dead" }
    $script:P.XP+=$mon.XP; $script:P.Gold+=$mon.G
    Msg "${YL}Victory over $($mon.N)! +$($mon.XP) XP +$($mon.G) gold${R}"
    Try-LevelUp; return "won"
}

function Try-LevelUp {
    $p=$script:P
    if ($p.XP -lt $p.XPNext) { return }
    $p.XP-=$p.XPNext; $p.Level+=1; $p.XPNext=[int]($p.XPNext*1.6)
    $p.MaxHP+=5; $p.HP=$p.MaxHP; $p.MaxMP+=3; $p.MP=$p.MaxMP; $p.ATK+=2; $p.DEF+=1
    Msg "${MA}*** LEVEL UP! Now Lv.$($p.Level)! All stats restored. ***${R}"
}

# ── Monster AI ────────────────────────────────────────────────
function Move-Monsters {
    $p=$script:P
    foreach ($mon in $script:MONS) {
        if ($mon.HP -le 0) { continue }
        if (([Math]::Abs($mon.X-$p.X)+[Math]::Abs($mon.Y-$p.Y)) -gt 12) { continue }
        $best=$null; $bd=999
        foreach ($dir in @(@{dx=1;dy=0},@{dx=-1;dy=0},@{dx=0;dy=1},@{dx=0;dy=-1})) {
            $nx=$mon.X+$dir.dx; $ny=$mon.Y+$dir.dy
            if ($nx -lt 0 -or $nx -ge $MW -or $ny -lt 0 -or $ny -ge $MH) { continue }
            if ($script:MAP[$ny,$nx] -eq '#') { continue }
            $occ=$false
            foreach ($om in $script:MONS) {
                if ($om -ne $mon -and $om.HP -gt 0 -and $om.X -eq $nx -and $om.Y -eq $ny) { $occ=$true; break }
            }
            if ($occ) { continue }
            $d=[Math]::Abs($nx-$p.X)+[Math]::Abs($ny-$p.Y)
            if ($d -lt $bd) { $bd=$d; $best=$dir }
        }
        if ($best) { $mon.X+=$best.dx; $mon.Y+=$best.dy }
    }
}

# ── Move Player ───────────────────────────────────────────────
function Move-Player($dx,$dy) {
    $p=$script:P; $nx=$p.X+$dx; $ny=$p.Y+$dy
    if ($nx -lt 0 -or $nx -ge $MW -or $ny -lt 0 -or $ny -ge $MH) { return "ok" }
    if ($script:MAP[$ny,$nx] -eq '#') { return "ok" }

    $mon=$null
    foreach ($m in $script:MONS) { if($m.HP -gt 0 -and $m.X -eq $nx -and $m.Y -eq $ny){$mon=$m;break} }
    if ($mon) { return (Do-Battle $mon) }

    $p.X=$nx; $p.Y=$ny

    foreach ($it in $script:ITEMS) {
        if ($it.Alive -and $it.X -eq $p.X -and $it.Y -eq $p.Y) {
            $it.Alive=$false
            if ($it.T -eq "gold") { $p.Gold+=$it.V; Msg "${YL}Picked up $($it.V) gold!${R}" }
            else { $p.Potions++; Msg "${BG}Found a potion!${R}" }
        }
    }
    if ($p.X -eq $script:SX -and $p.Y -eq $script:SY) { return "stairs" }
    Move-Monsters
    return "ok"
}

# ── Stats Screen ──────────────────────────────────────────────
function Show-Stats {
    [Console]::Clear()
    $p=$script:P
    Write-Host ""
    Write-Host "  === CHARACTER STATS ===" -ForegroundColor Cyan
    Write-Host "  Name  : $($p.Name) the $($p.Class)" -ForegroundColor White
    Write-Host "  Level : $($p.Level)  (XP: $($p.XP) / $($p.XPNext))" -ForegroundColor Yellow
    Write-Host "  HP    : $($p.HP) / $($p.MaxHP)" -ForegroundColor Red
    Write-Host "  MP    : $($p.MP) / $($p.MaxMP)" -ForegroundColor Blue
    Write-Host "  ATK   : $($p.ATK)    DEF : $($p.DEF)" -ForegroundColor Magenta
    Write-Host "  Gold  : $($p.Gold)    Potions : $($p.Potions)" -ForegroundColor Yellow
    Write-Host "  Floor : $($p.Floor) / 5" -ForegroundColor White
    Write-Host ""
    Write-Host "  Monster key:  s=Slime  g=Goblin  k=Skeleton  T=Troll  K=DarkKnight  D=Dragon" -ForegroundColor DarkGray
    Write-Host "  Items:  * = Gold    ! = Potion    > = Stairs to next floor" -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "  Press any key to return..." -ForegroundColor DarkGray
    $null=[Console]::ReadKey($true)
}

# ── Character Creation ────────────────────────────────────────
function New-Character {
    [Console]::Clear()
    Write-Host ""
    Write-Host "  +==========================================+" -ForegroundColor Yellow
    Write-Host "       DUNGEON QUEST REMASTERED" -ForegroundColor Yellow
    Write-Host "       Explore 5 floors to win!" -ForegroundColor Yellow
    Write-Host "  +==========================================+" -ForegroundColor Yellow
    Write-Host ""
    $name=Read-Host "  Your hero's name"
    if (-not $name) { $name="Hero" }
    Write-Host ""
    Write-Host "  Choose your class:" -ForegroundColor Cyan
    Write-Host "  1. Warrior  -- HP:30  MP:5   ATK:8   DEF:5" -ForegroundColor White
    Write-Host "  2. Mage     -- HP:18  MP:20  ATK:12  DEF:2" -ForegroundColor White
    Write-Host "  3. Rogue    -- HP:24  MP:10  ATK:10  DEF:3" -ForegroundColor White
    do { $c=Read-Host "`n  Choice (1-3)" } while ($c -notin "1","2","3")
    $cn=@{"1"="Warrior";"2"="Mage";"3"="Rogue"}[$c]
    $cb=@{Warrior=@{HP=30;MP=5;ATK=8;DEF=5};Mage=@{HP=18;MP=20;ATK=12;DEF=2};Rogue=@{HP=24;MP=10;ATK=10;DEF=3}}[$cn]
    $script:P=@{Name=$name;Class=$cn;HP=$cb.HP;MaxHP=$cb.HP;MP=$cb.MP;MaxMP=$cb.MP
        ATK=$cb.ATK;DEF=$cb.DEF;Level=1;XP=0;XPNext=20;Gold=10;Potions=2;Floor=1;X=0;Y=0}
    Write-Host ""
    Write-Host "  $name the $cn enters the dungeon..." -ForegroundColor Green
    Start-Sleep 1
}

# ── End Screens ───────────────────────────────────────────────
function Show-Win {
    [Console]::Clear()
    Write-Host ""; Write-Host "  +==========================================+" -ForegroundColor Yellow
    Write-Host "  |         YOU CLEARED THE DUNGEON!         |" -ForegroundColor Yellow
    Write-Host "  +==========================================+" -ForegroundColor Yellow
    Write-Host ""; Write-Host "  $($script:P.Name) the $($script:P.Class) was victorious!" -ForegroundColor Cyan
    Write-Host "  Level: $($script:P.Level)   Gold: $($script:P.Gold)" -ForegroundColor Green; Write-Host ""
}
function Show-GameOver {
    [Console]::Clear()
    Write-Host ""; Write-Host "  +==========================================+" -ForegroundColor Red
    Write-Host "  |               GAME  OVER                 |" -ForegroundColor Red
    Write-Host "  +==========================================+" -ForegroundColor Red
    Write-Host ""; Write-Host "  $($script:P.Name) fell on Floor $($script:P.Floor)." -ForegroundColor DarkGray; Write-Host ""
}

# ── MAIN ──────────────────────────────────────────────────────
New-Character
Enter-Floor $script:P.Floor
Msg "${WH}Find the stairs ${BC}>${WH} to descend. Walk into monsters to fight!${R}"

$running=$true
while ($running) {
    Render
    $key=[Console]::ReadKey($true)
    $ch=$key.KeyChar.ToString().ToLower(); $kc=$key.Key
    $dx=0; $dy=0
    switch ($ch) { 'w'{$dy=-1} 's'{$dy=1} 'a'{$dx=-1} 'd'{$dx=1}
                   'q'{$running=$false;continue} 'i'{Show-Stats;continue} }
    switch ($kc) { "UpArrow"{$dy=-1} "DownArrow"{$dy=1} "LeftArrow"{$dx=-1} "RightArrow"{$dx=1} }
    if ($dx -eq 0 -and $dy -eq 0) { continue }

    $result=Move-Player $dx $dy
    switch ($result) {
        "dead"   { Show-GameOver; $running=$false }
        "stairs" {
            if ($script:P.Floor -ge 5) { Show-Win; $running=$false }
            else { $script:P.Floor++; Enter-Floor $script:P.Floor; Msg "${BC}You descend to Floor $($script:P.Floor).${R}" }
        }
    }
}

[Console]::CursorVisible=$true
Write-Host "  Thanks for playing! Press Enter to exit." -ForegroundColor Gray
$null=Read-Host
