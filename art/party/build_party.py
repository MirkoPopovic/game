"""Party characters: warrior, ranger, mage, rogue. Same skeleton and animation set
(Idle, Run, Attack, Death); each has its own look, weapon and attack motion.
Usage: python3 build_party.py <out_dir> <class>   (class: warrior|ranger|mage|rogue)"""
import sys
sys.path.insert(0, '/home/claude/char')
from rig_lib import *
from mathutils import Vector

OUT, CLS = sys.argv[-2], sys.argv[-1]
reset_scene()

BONES = humanoid_bones(hip_z=0.92, chest_top=1.40, head_top=1.76, shoulder=(0.2, 1.35),
                       elbow=(0.23, 1.09), wrist=(0.245, 0.85), hand_end=(0.25, 0.75),
                       knee_z=0.5, ankle_z=0.09, leg_x=0.1, toe=(-0.13, 0.03),
                       cape=((0, 0.12, 1.36), (0, 0.16, 0.78)) if CLS in ('warrior', 'ranger') else None)
NAMES = [b[0] for b in BONES]
arm = make_armature(CLS.capitalize() + 'Rig', BONES)
B = Builder(NAMES)

SKIN = make_mat('Skin', '#E0B48C', rough=0.7)
DARK = make_mat('Dark', '#161214')
EYE = make_mat('Eyes', '#1B1B22')

# ------------------------------------------------------------------ palettes
P = {
    'warrior': dict(top='#7D8288', top_metal=True, trim='#A8322D', pants='#3B3530', boots='#4A3424',
                    hair='#5A3A22', belt='#3A2618'),
    'ranger': dict(top='#3F6B3A', top_metal=False, trim='#7A5A33', pants='#4C4232', boots='#4A3424',
                   hair='#8A5A2B', belt='#4A3220'),
    'mage': dict(top='#2F4E9C', top_metal=False, trim='#D9B44A', pants='#26325A', boots='#2A2230',
                 hair='#CFCFD6', belt='#D9B44A'),
    'rogue': dict(top='#3A3342', top_metal=False, trim='#7B2D3A', pants='#262229', boots='#1E1A1E',
                  hair='#2A1E1A', belt='#5A3A2A'),
}[CLS]
M = dict(
    top=make_mat('Top', P['top'], rough=0.45 if P['top_metal'] else 0.85, metal=0.7 if P['top_metal'] else 0.0),
    trim=make_mat('Trim', P['trim'], rough=0.6),
    pants=make_mat('Pants', P['pants']),
    boots=make_mat('Boots', P['boots']),
    hair=make_mat('Hair', P['hair']),
    belt=make_mat('Belt', P['belt'], rough=0.6, metal=0.3 if CLS == 'mage' else 0.0),
    steel=make_mat('Steel', '#C8CDD3', rough=0.3, metal=0.9),
    wood=make_mat('Wood', '#6B4A2E'),
    leather=make_mat('Leather', '#6A4528'),
    gold=make_mat('Gold', '#D4A944', rough=0.4, metal=0.8),
    glow=make_mat('Glow', '#6FD3FF', emit='#6FD3FF', strength=5.0),
)

# ------------------------------------------------------------------ body (shared)
robe = CLS == 'mage'
B.box((0, 0, 0.95), (0.27, 0.18, 0.12), 'hips', M['pants'])
B.cyl((0, 0, 0.99), (0, 0, 1.05), 0.17, 0.17, 'hips', M['belt'], segs=10, sxy=(1, 0.8))
B.box((0, 0, 1.13), (0.27, 0.18, 0.16), 'spine', M['top'])
B.box((0, 0, 1.29), (0.33, 0.2, 0.2), 'chest', M['top'], taper=(1.1, 1.05))
if robe:
    B.cyl((0, 0, 1.02), (0, 0, 0.22), 0.17, 0.3, 'hips', M['top'], segs=12, sxy=(1, 0.85))
    B.cyl((0, 0, 0.26), (0, 0, 0.21), 0.293, 0.303, 'hips', M['trim'], segs=12, sxy=(1, 0.85))
    B.box((0, -0.16, 0.62), (0.07, 0.012, 0.75), 'hips', M['trim'])
elif CLS == 'warrior':
    B.box((0, -0.105, 1.1), (0.2, 0.02, 0.5), 'spine', M['trim'])                    # tabard
    B.box((0, -0.1, 0.82), (0.2, 0.02, 0.22), 'hips', M['trim'], taper=(1.1, 1))
    for sx in (1, -1):                                                               # pauldrons
        B.uvs((0.21 * sx, 0, 1.36), 0.1, f'upperarm.{"L" if sx > 0 else "R"}', M['steel'],
              scale=(1.1, 1, 0.8), u=10, v=6, keep=lambda c: c.z > 1.33)
else:
    B.box((0, -0.1, 0.84), (0.24, 0.02, 0.2), 'hips', M['top'], taper=(1.1, 1))      # tunic skirt
    B.box((0, 0.1, 0.84), (0.24, 0.02, 0.2), 'hips', M['top'], taper=(1.1, 1))

# head
HZ = 1.56
B.ico((0, -0.01, HZ), 0.13, 'head', SKIN, scale=(0.92, 1, 1.12))
B.box((0, -0.03, HZ - 0.15), (0.09, 0.09, 0.08), 'head', SKIN)                      # neck
for sx in (1, -1):
    B.box((0.045 * sx, -0.125, HZ + 0.015), (0.03, 0.012, 0.025), 'head', EYE)
B.box((0, -0.13, HZ - 0.02), (0.03, 0.03, 0.05), 'head', SKIN)                       # nose

if CLS == 'warrior':
    B.uvs((0, 0, HZ + 0.03), 0.145, 'head', M['steel'], scale=(1, 1.05, 1), u=12, v=8,
          keep=lambda c: c.z > HZ + 0.02 or c.y > 0.02)
    B.box((0, -0.14, HZ + 0.02), (0.025, 0.02, 0.12), 'head', M['steel'])            # nose guard
    B.box((0, 0.02, HZ + 0.17), (0.02, 0.2, 0.05), 'head', M['trim'])                # crest
elif CLS == 'ranger':
    B.uvs((0, 0.01, HZ + 0.02), 0.165, 'head', M['top'], scale=(1, 1.05, 1.1), u=12, v=8,
          keep=lambda c: not (c.y < -0.06 and c.z < HZ + 0.1))
    B.cyl((0, 0.08, HZ + 0.06), (0, 0.24, HZ - 0.1), 0.1, 0.0, 'head', M['top'], segs=6)
    B.uvs((0, 0.0, HZ - 0.02), 0.14, 'head', M['hair'], scale=(1, 1, 0.6), u=10, v=6,
          keep=lambda c: c.y > 0.0)
elif CLS == 'mage':
    B.cyl((0, 0, HZ + 0.1), (0, 0, HZ + 0.13), 0.26, 0.26, 'head', M['top'], segs=14)  # brim
    B.cyl((0, 0, HZ + 0.12), (0.03, 0.08, HZ + 0.52), 0.15, 0.0, 'head', M['top'], segs=10)
    B.cyl((0, 0, HZ + 0.13), (0, 0, HZ + 0.17), 0.152, 0.145, 'head', M['trim'], segs=12)
    B.box((0, -0.06, HZ - 0.15), (0.12, 0.07, 0.16), 'head', M['hair'], taper=(0.5, 0.6))  # beard
    B.uvs((0, 0.02, HZ), 0.135, 'head', M['hair'], scale=(1, 1, 0.9), u=10, v=6,
          keep=lambda c: c.y > 0.03)
else:  # rogue
    B.uvs((0, 0.01, HZ + 0.02), 0.165, 'head', M['top'], scale=(1, 1.05, 1.1), u=12, v=8,
          keep=lambda c: not (c.y < -0.06 and c.z < HZ + 0.1 and c.z > HZ - 0.05))
    B.box((0, -0.11, HZ - 0.07), (0.2, 0.07, 0.09), 'head', DARK, taper=(0.8, 1))      # face mask

# limbs
for s, sx in (('L', 1), ('R', -1)):
    B.cyl((0.2 * sx, 0, 1.35), (0.23 * sx, 0, 1.09), 0.058, 0.052, f'upperarm.{s}', M['top'])
    if robe:
        B.cyl((0.23 * sx, 0, 1.1), (0.245 * sx, 0, 0.87), 0.055, 0.09, f'forearm.{s}', M['top'], segs=8)
        B.cyl((0.245 * sx, 0, 0.89), (0.246 * sx, 0, 0.86), 0.091, 0.093, f'forearm.{s}', M['trim'], segs=8)
    else:
        B.cyl((0.23 * sx, 0, 1.09), (0.245 * sx, 0, 0.85), 0.05, 0.045, f'forearm.{s}', SKIN if CLS != 'warrior' else M['top'])
        B.cyl((0.235 * sx, 0, 1.0), (0.245 * sx, 0, 0.86), 0.056, 0.052, f'forearm.{s}', M['leather'])
    B.box((0.25 * sx, 0, 0.79), (0.07, 0.08, 0.1), f'hand.{s}', SKIN if CLS != 'warrior' else M['leather'], taper=(0.9, 0.9))
    x = 0.1 * sx
    if not robe:
        B.cyl((x, 0, 0.93), (x, 0, 0.5), 0.07, 0.06, f'thigh.{s}', M['pants'])
        B.cyl((x, 0, 0.5), (x, 0, 0.09), 0.058, 0.05, f'shin.{s}', M['pants'])
        B.cyl((x, 0, 0.34), (x, 0, 0.1), 0.065, 0.06, f'shin.{s}', M['boots'])
    else:
        B.cyl((x, 0, 0.5), (x, 0, 0.09), 0.05, 0.045, f'shin.{s}', M['pants'])
    B.box((x, -0.03, 0.045), (0.1, 0.21, 0.09), f'foot.{s}', M['boots'], taper=(0.85, 0.75))

if CLS == 'warrior':
    B.box((0, 0.13, 1.07), (0.34, 0.02, 0.62), 'cape', M['trim'], taper=(0.85, 1))   # cape
elif CLS == 'ranger':
    B.box((0, 0.13, 1.07), (0.32, 0.02, 0.6), 'cape', M['top'], taper=(0.8, 1))
    B.cyl((0.08, 0.14, 1.0), (-0.06, 0.15, 1.42), 0.05, 0.05, 'chest', M['leather'], segs=8)  # quiver
    for dx in (-0.02, 0.01, 0.04):
        B.cyl((dx - 0.04, 0.15, 1.4), (dx - 0.07, 0.16, 1.52), 0.008, 0.008, 'chest', M['wood'], segs=4)
        B.box((dx - 0.075, 0.16, 1.53), (0.025, 0.005, 0.04), 'chest', M['trim'])

body = B.to_object(CLS.capitalize() + 'Body', arm)
export_objects = {arm.name, body.name}

# ------------------------------------------------------------------ weapons
GR = (-0.25, 0.0, 0.8)   # right grip
GL = (0.25, 0.0, 0.8)    # left grip
if CLS == 'warrior':
    S = Builder([])
    hx, hz = GR[0], GR[2]
    S.cyl((hx, 0.06, hz), (hx, -0.05, hz), 0.017, 0.017, None, M['leather'], segs=6)
    S.ico((hx, 0.075, hz), 0.026, None, M['gold'], sub=1)
    S.box((hx, -0.06, hz), (0.03, 0.025, 0.16), None, M['gold'])
    blade = S.box((hx, -0.34, hz), (0.014, 0.54, 0.06), None, M['steel'])
    for v in blade:
        if v.co.y < -0.6:
            v.co.z = hz
            v.co.y -= 0.05
    sword = S.to_object('Sword')
    attach_to_bone(sword, arm, 'hand.R')
    T = Builder([])
    T.cyl((0.30, 0, 1.0), (0.335, 0, 1.0), 0.2, 0.2, None, M['wood'], segs=12)
    T.cyl((0.33, 0, 1.0), (0.345, 0, 1.0), 0.07, 0.06, None, M['steel'], segs=10)
    T.cyl((0.30, 0, 1.0), (0.338, 0, 1.0), 0.21, 0.21, None, M['steel'], segs=12)
    shield = T.to_object('Shield')
    attach_to_bone(shield, arm, 'forearm.L')
    export_objects |= {'Sword', 'Shield'}
elif CLS == 'ranger':
    W = Builder([])
    hx, hz = GL[0], GL[2]
    # The bow lies along Y in the rest pose, bulging down; aiming (arm forward) stands it up.
    pts = [(-0.45, 0.06), (-0.3, -0.03), (-0.15, -0.075), (0.0, -0.09), (0.15, -0.075), (0.3, -0.03), (0.45, 0.06)]
    for (y1, z1), (y2, z2) in zip(pts, pts[1:]):
        W.cyl((hx, y1, hz + z1), (hx, y2, hz + z2), 0.016, 0.016, None, M['wood'], segs=5)
    W.cyl((hx, -0.06, hz - 0.09), (hx, 0.06, hz - 0.09), 0.024, 0.024, None, M['leather'], segs=6)
    W.cyl((hx, -0.45, hz + 0.06), (hx, 0.45, hz + 0.06), 0.003, 0.003, None, DARK, segs=4)
    bow = W.to_object('Bow')
    attach_to_bone(bow, arm, 'hand.L')
    add_marker('CastPoint', arm, 'hand.L', (hx, 0.0, hz - 0.12))
    export_objects |= {'Bow', 'CastPoint'}
elif CLS == 'mage':
    S = Builder([])
    hx, hz = GR[0], GR[2]
    S.cyl((hx, 0, 0.06), (hx, 0, 1.62), 0.021, 0.025, None, M['wood'], segs=6)
    S.cyl((hx, 0, hz - 0.05), (hx, 0, hz + 0.05), 0.03, 0.03, None, M['leather'], segs=6)
    for a in (0, 120, 240):
        d = Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        p1 = Vector((hx, 0, 1.6)) + d * 0.03
        S.cyl(p1, p1 + d * 0.05 + Vector((0, 0, 0.16)), 0.016, 0.004, None, M['gold'], segs=4)
    S.ico((hx, 0, 1.72), 0.055, None, M['glow'], scale=(1, 1, 1.5), sub=1)
    staff = S.to_object('Staff')
    attach_to_bone(staff, arm, 'hand.R')
    add_marker('CastPoint', arm, 'hand.L', (GL[0] + 0.01, 0.0, 0.66))
    export_objects |= {'Staff', 'CastPoint'}
else:  # rogue: a dagger in each hand, blades forward
    for side, g in (('R', GR), ('L', GL)):
        D = Builder([])
        hx, hz = g[0], g[2]
        D.cyl((hx, 0.05, hz), (hx, -0.04, hz), 0.014, 0.014, None, M['leather'], segs=6)
        D.box((hx, -0.05, hz), (0.02, 0.02, 0.09), None, M['gold'])
        blade = D.box((hx, -0.17, hz), (0.01, 0.22, 0.04), None, M['steel'])
        for v in blade:
            if v.co.y < -0.25:
                v.co.z = hz
        name = 'Dagger' + side
        D.to_object(name)
        attach_to_bone(bpy.data.objects[name], arm, 'hand.' + side)
        export_objects.add(name)

# ------------------------------------------------------------------ animations
A = Animator(arm)
right_hand = {
    'warrior': {'upperarm.R': [('Y', 10), ('X', -12)], 'forearm.R': [('X', -40)], 'hand.R': [('X', 55)]},
    'ranger': {'upperarm.R': [('Y', 8), ('X', -6)], 'forearm.R': [('X', -20)]},
    'mage': {'upperarm.R': [('Y', 8), ('X', -18)], 'forearm.R': [('X', -45)], 'hand.R': [('X', 63)]},
    'rogue': {'upperarm.R': [('Y', 12), ('X', -10)], 'forearm.R': [('X', -50)], 'hand.R': [('X', 40)]},
}[CLS]
left_hand = {
    'warrior': {'upperarm.L': [('Y', -14), ('X', -20)], 'forearm.L': [('X', -70)]},
    'ranger': {'upperarm.L': [('Y', -8), ('X', -10)], 'forearm.L': [('X', -30)]},
    'mage': {'upperarm.L': [('Y', -10), ('X', -8)], 'forearm.L': [('X', -40)], 'hand.L': [('X', -10)]},
    'rogue': {'upperarm.L': [('Y', -12), ('X', -10)], 'forearm.L': [('X', -50)], 'hand.L': [('X', 40)]},
}[CLS]
STANCE = merge({
    'loc': {'hips': (0, 0, -0.02)},
    'spine': [('X', 5)], 'head': [('X', -3)],
    'thigh.L': [('Y', -3), ('X', -6)], 'thigh.R': [('Y', 3), ('X', -6)],
    'shin.L': [('X', 11)], 'shin.R': [('X', 11)], 'foot.L': [('X', -5)], 'foot.R': [('X', -5)],
}, right_hand, left_hand)
if CLS == 'rogue':
    STANCE = merge(STANCE, {'loc': {'hips': (0, 0, -0.06)}, 'spine': [('X', 14)], 'head': [('X', -10)],
                            'thigh.L': [('Y', -6), ('X', -20)], 'thigh.R': [('Y', 6), ('X', -10)],
                            'shin.L': [('X', 32)], 'shin.R': [('X', 22)]})
BREATH = merge(STANCE, {'loc': {'hips': (0, 0, STANCE['loc']['hips'][2] - 0.012)},
                        'chest': [('X', -2)], 'head': [('X', STANCE['head'][0][1] + 3), ('Z', -4)]})
A.action('Idle', [0, 24, 48], [STANCE, BREATH, STANCE], loop=True)


def arms_run(f, swing, amp):
    out = {}
    if CLS in ('mage', 'warrior'):
        out['upperarm.L'] = [('Y', -12), ('X', -30 * swing)]
        out['forearm.L'] = [('X', -55)]
    else:
        out['upperarm.L'] = [('Y', -12), ('X', -30 * swing)]
        out['forearm.L'] = [('X', -50)]
        out['upperarm.R'] = [('Y', 12), ('X', 30 * swing)]
        out['forearm.R'] = [('X', -50)]
    return out


A.action('Run', [0, 4, 8, 12, 16],
         [run_cycle(f, STANCE, leg_amp=0.85, lean=12, bob=0.9, extra=arms_run) for f in (0, 4, 8, 12, 16)], loop=True)

if CLS == 'warrior':
    # Slash: sword raised over the right shoulder (0->6), down and across, hit at 10 (0.42 s)
    W1 = merge(STANCE, {'spine': [('X', -4), ('Z', 18)], 'chest': [('Z', 14)], 'head': [('Z', -12)],
                        'upperarm.R': [('Y', 25), ('X', -150)], 'forearm.R': [('X', -60)], 'hand.R': [('X', 20)],
                        'thigh.L': [('Y', -3), ('X', -18)], 'shin.L': [('X', 20)]})
    W2 = merge(STANCE, {'loc': {'hips': (0, -0.1, -0.06)}, 'spine': [('X', 22), ('Z', -20)], 'chest': [('Z', -16)],
                        'head': [('X', -14), ('Z', 18)],
                        'upperarm.R': [('Y', 50), ('X', -70)], 'forearm.R': [('X', -10)], 'hand.R': [('X', 60)],
                        'thigh.L': [('Y', -3), ('X', -40)], 'shin.L': [('X', 40)], 'thigh.R': [('Y', 3), ('X', 15)]})
    W3 = merge(W2, {'upperarm.R': [('Y', 65), ('X', -45)], 'chest': [('Z', -24)], 'hand.R': [('X', 75)]})
    A.action('Attack', [0, 6, 10, 14, 24], [STANCE, W1, W2, W3, STANCE], loop=False)
elif CLS == 'ranger':
    # Shot: raise the bow (0->8), draw (8->14), release at 15 (0.62 s), recover by 26
    AIM = {'spine': [('X', 2), ('Z', 35)], 'chest': [('Z', 20)], 'head': [('Z', -45)],
           'upperarm.L': [('Y', -2), ('X', -88)], 'forearm.L': [('X', -2)], 'hand.L': [('Y', 0)]}
    R1 = merge(STANCE, AIM, {'upperarm.R': [('Y', 30), ('X', -80)], 'forearm.R': [('X', -120)]})
    R2 = merge(STANCE, AIM, {'upperarm.R': [('Y', 80), ('X', -88)], 'forearm.R': [('X', -150)],
                             'chest': [('Z', 26)]})
    R3 = merge(STANCE, AIM, {'upperarm.R': [('Y', 95), ('X', -80)], 'forearm.R': [('X', -95)],
                             'chest': [('Z', 28)]})
    A.action('Attack', [0, 8, 14, 15, 20, 28], [STANCE, R1, R2, R3, R3, STANCE], loop=False)
elif CLS == 'mage':
    # Cast: staff up, left hand drawn back (0->8), thrust at 11 (0.46 s), recover by 26
    C1 = merge(STANCE, {'loc': {'hips': (0, 0.02, -0.03)}, 'spine': [('X', -4)], 'chest': [('Z', 26)],
                        'head': [('Z', -20)],
                        'upperarm.R': [('Y', 15), ('X', -70)], 'forearm.R': [('X', -40)], 'hand.R': [('X', 110)],
                        'upperarm.L': [('Y', -22), ('X', 40)], 'forearm.L': [('X', -100)], 'hand.L': [('X', -30)]})
    C2 = merge(STANCE, {'loc': {'hips': (0, -0.04, -0.05)}, 'spine': [('X', 12)], 'chest': [('Z', -28)],
                        'head': [('X', -8), ('Z', 26)],
                        'upperarm.R': [('Y', 25), ('X', -40)], 'forearm.R': [('X', -30)], 'hand.R': [('X', 85)],
                        'upperarm.L': [('Y', -4), ('X', -88)], 'forearm.L': [('X', -4)], 'hand.L': [('X', -8)],
                        'thigh.L': [('Y', -3), ('X', -26)], 'shin.L': [('X', 22)]})
    C3 = merge(C2, {'chest': [('Z', -24)], 'forearm.L': [('X', -14)], 'hand.L': [('X', -20)]})
    A.action('Attack', [0, 8, 11, 16, 26], [STANCE, C1, C2, C3, STANCE], loop=False)
else:
    # Double stab: right at 7 (0.29 s), left at 11, recover by 20
    S1 = merge(STANCE, {'spine': [('X', 10), ('Z', 15)], 'chest': [('Z', 15)],
                        'upperarm.R': [('Y', 20), ('X', 10)], 'forearm.R': [('X', -110)], 'hand.R': [('X', 20)]})
    S2 = merge(STANCE, {'loc': {'hips': (0, -0.12, -0.08)}, 'spine': [('X', 24), ('Z', -12)], 'chest': [('Z', -12)],
                        'upperarm.R': [('Y', 8), ('X', -85)], 'forearm.R': [('X', -5)], 'hand.R': [('X', 5)],
                        'upperarm.L': [('Y', -15), ('X', 10)], 'forearm.L': [('X', -110)],
                        'thigh.R': [('Y', 6), ('X', -45)], 'shin.R': [('X', 45)], 'thigh.L': [('Y', -6), ('X', 15)]})
    S3 = merge(S2, {'spine': [('X', 24), ('Z', 14)], 'chest': [('Z', 12)],
                    'upperarm.R': [('Y', 20), ('X', -20)], 'forearm.R': [('X', -100)],
                    'upperarm.L': [('Y', -8), ('X', -85)], 'forearm.L': [('X', -5)], 'hand.L': [('X', 5)]})
    A.action('Attack', [0, 4, 7, 11, 20], [STANCE, S1, S2, S3, STANCE], loop=False)

# Death: stagger, knees give way, fall on the back
D1 = merge(STANCE, {'spine': [('X', -12)], 'chest': [('X', -10)], 'head': [('X', -8)],
                    'upperarm.R': [('Y', 30), ('X', -40)], 'upperarm.L': [('Y', -30), ('X', -40)]})
D2 = merge(STANCE, {'root': [('X', -25)], 'loc': {'hips': (0, 0, -0.25)}, 'spine': [('X', 5)], 'head': [('X', 10)],
                    'thigh.L': [('Y', -10), ('X', -55)], 'thigh.R': [('Y', 10), ('X', -40)],
                    'shin.L': [('X', 85)], 'shin.R': [('X', 70)],
                    'upperarm.R': [('Y', 40), ('X', -20)], 'upperarm.L': [('Y', -40), ('X', -25)]})
D3 = {'root': [('X', -86)], 'loc': {'root': (0, 0.05, 0.17), 'hips': (0, 0, -0.05)},
      'spine': [('X', -4)], 'head': [('X', -15), ('Z', 25)],
      'thigh.L': [('Y', -14), ('X', -30)], 'thigh.R': [('Y', 12), ('X', -10)],
      'shin.L': [('X', 40)], 'shin.R': [('X', 15)],
      'upperarm.R': [('Y', 70), ('X', -10)], 'forearm.R': [('X', -20)],
      'upperarm.L': [('Y', -60), ('X', -20)], 'forearm.L': [('X', -30)]}
D4 = merge(D3, {'loc': {'root': (0, 0.05, 0.14), 'hips': (0, 0, -0.05)}, 'head': [('X', -20), ('Z', 35)]})
A.action('Death', [0, 4, 11, 18, 24], [STANCE, D1, D2, D3, D4], loop=False)

A.rest()
save_and_export(OUT, CLS, export_objects)
print('DONE', CLS, sorted(export_objects))
