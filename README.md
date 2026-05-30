# DUNGEON QUEST REMASTERED

A visual terminal RPG written in PowerShell. Explore 5 dungeon floors, fight monsters, collect loot, and reach the final stairs to win.

## Requirements

- Windows 10 or later (ANSI color support required)
- PowerShell 5.1+

## How to Run

```powershell
.\rpg.ps1
```

## Controls

| Key | Action |
|-----|--------|
| W / A / S / D or Arrow Keys | Move |
| I | View character stats |
| Q | Quit |

## Classes

| Class | HP | MP | ATK | DEF |
|-------|----|----|-----|-----|
| Warrior | 30 | 5 | 8 | 5 |
| Mage | 18 | 20 | 12 | 2 |
| Rogue | 24 | 10 | 10 | 3 |

## Map Legend

| Symbol | Meaning |
|--------|---------|
| `@` | Your character |
| `>` | Stairs to next floor |
| `*` | Gold |
| `!` | Potion |
| `s` | Slime |
| `g` | Goblin |
| `k` | Skeleton |
| `T` | Troll |
| `K` | Dark Knight |
| `D` | Dragon |

## Battle

Walk into a monster to start combat. Choose from:
1. **Attack** — physical strike
2. **Magic** — costs 3 MP, higher damage
3. **Use Potion** — restore HP
4. **Run Away** — 50% chance to escape
