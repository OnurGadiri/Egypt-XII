"""Read CMU subject 09's Acclaim data in Blender. Axes are right-handed, +Z forward."""
from math import radians
from mathutils import Euler, Vector


def rotation(values):
    return Euler(tuple(radians(float(n)) for n in values), "XYZ").to_quaternion()


def read_take(path):
    # The subject file uses XYZ joint axes and 0.45 units per inch.
    text = path.with_name("09.asf").read_text()
    body, tree = text.split(":bonedata")[1].split(":hierarchy")
    joints = {}
    for block in body.split("begin")[1:]:
        rows = [row.split() for row in block.splitlines() if row.strip()]
        info = {row[0]: row[1:] for row in rows}
        axis = rotation(info["axis"][:3])
        link = Vector(tuple(map(float, info["direction"]))) * (float(info["length"][0])*.0254/.45)
        joints[info["name"][0]] = (axis, link, info.get("dof", []))
    parents = {}
    for row in tree.splitlines():
        chain = row.split()
        for child in chain[1:]:
            parents[child] = chain[0]
    frames = []
    for row in path.read_text().splitlines():
        cols = row.split()
        if not cols or row[0] in "#:": continue
        if cols[0].isdigit():
            frames.append({})
        else:
            frames[-1][cols[0]] = list(map(float, cols[1:]))
    result = []
    for data in frames:
        pos = {"root": Vector(data["root"][:3])*(.0254/.45)}
        rot = {"root": rotation(data["root"][3:])}
        for child, parent in parents.items():
            axis, link, dof = joints[child]
            channels = dict(zip(dof, data.get(child, [])))
            motion = rotation(channels.get(name, 0.) for name in ("rx", "ry", "rz"))
            rot[child] = rot[parent] @ axis @ motion @ axis.inverted()
            pos[child] = pos[parent] + rot[child] @ link
        result.append((pos, rot))
    return result

class RunningTake:
    """Close the loop across two left strikes, keeping the two steps distinct."""
    def __init__(self, path):
        if path.name != "09_11.amc":
            raise ValueError("The contact markers are for subject 09, trial 11")
        self.frames = read_take(path)
        self.start, self.period = 6, 93
        self.end = self.start + self.period

    def sample(self, t):
        # Blend overlapping strides at the join, across 100 ms of source time.
        u = self.start + t*self.period
        if u > self.end-6:
            u -= self.period
        p, r = self.interpolate(u)
        if u < self.start+6:
            q, s = self.interpolate(u+self.period)
            x = (u-self.start+6)/12
            w = x*x*(3-2*x)
            p = {n: q[n].lerp(p[n], w) for n in p}
            r = {n: s[n].slerp(r[n], w) for n in r}
        return p, r

    def interpolate(self, u):
        i = int(u)
        a, b = self.frames[i]
        c, d = self.frames[i+1]
        p = {n: a[n].lerp(c[n], u-i) for n in a}
        r = {n: b[n].slerp(d[n], u-i) for n in b}
        # Remove linear travel before joining the ends of the clip.
        origin = self.frames[self.start][0]["root"].lerp(
            self.frames[self.end][0]["root"], (u-self.start)/self.period)
        origin.y = 0
        return {n: point-origin for n, point in p.items()}, r
