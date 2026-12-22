// Simplified mass-spring check of the JBeam bodies: stability at rest and breaking on impact.
// It is not the BeamNG solver, it only catches unstable or unbreakable setups.
const fs = require("fs")
const path = require("path")

const STEP = 1 / 2000
const GRAVITY = -9.81
const CAR_MASS = 1400
const CAR_STIFFNESS = 400000

function loadBody(name, variables) {
  const file = path.join(__dirname, "..", "mod", "vehicles", name, name + ".jbeam")
  const part = JSON.parse(fs.readFileSync(file, "utf8"))[name]
  const read = value => {
    if (value === "FLT_MAX") return Infinity
    if (typeof value !== "string" || !value.includes("$")) return value
    const text = value.replace(/^\$=/, "").replace(/\$gd_[a-z]+/g, key => {
      if (!(key in variables)) throw new Error("missing variable " + key)
      return "(" + variables[key] + ")"
    })
    return eval(text)
  }
  const expand = rows => {
    let options = {}
    const result = []
    for (const row of rows.slice(1)) {
      if (Array.isArray(row)) result.push({ row: row.map(read), options })
      else options = Object.assign({}, options, Object.fromEntries(Object.entries(row).map(([key, value]) => [key, read(value)])))
    }
    return result
  }
  const nodes = {}
  for (const { row, options } of expand(part.nodes)) {
    if (nodes[row[0]]) throw new Error("duplicate node " + row[0])
    nodes[row[0]] = { start: row.slice(1), pos: row.slice(1), vel: [0, 0, 0], force: [0, 0, 0], mass: options.nodeWeight, fixed: options.fixed === true, solid: options.collision && !options.fixed }
  }
  const seen = new Set()
  const beams = expand(part.beams).map(({ row, options }) => {
    const [first, second] = row.map(id => { if (!nodes[id]) throw new Error("unknown node " + id); return nodes[id] })
    const key = [...row].sort().join("-")
    if (seen.has(key)) throw new Error("duplicate beam " + key)
    seen.add(key)
    const length = Math.hypot(...first.pos.map((value, axis) => value - second.pos[axis]))
    if (length < 0.01) throw new Error("zero length beam " + key)
    return { first, second, length, spring: options.beamSpring, damp: options.beamDamp, strength: options.beamStrength, group: options.breakGroup, broken: false }
  })
  for (const { row } of expand(part.triangles)) for (const id of row) if (!nodes[id]) throw new Error("unknown triangle node " + id)
  return { nodes: Object.values(nodes), byName: nodes, beams }
}

function simulate(body, seconds, car) {
  for (let time = 0; time < seconds; time += STEP) {
    for (const node of body.nodes) node.force = [0, 0, node.mass * GRAVITY]
    for (const beam of body.beams) {
      if (beam.broken) continue
      const delta = beam.second.pos.map((value, axis) => value - beam.first.pos[axis])
      const length = Math.hypot(...delta)
      const speed = delta.reduce((sum, value, axis) => sum + value / length * (beam.second.vel[axis] - beam.first.vel[axis]), 0)
      const force = (length - beam.length) * beam.spring + speed * beam.damp
      if (Math.abs(force) > beam.strength) {
        for (const other of body.beams) if (other === beam || (beam.group && other.group === beam.group)) other.broken = true
        continue
      }
      for (let axis = 0; axis < 3; axis++) {
        beam.first.force[axis] += force * delta[axis] / length
        beam.second.force[axis] -= force * delta[axis] / length
      }
    }
    if (car) {
      // zderzak dotyka wezlow do wysokosci metra, z miekka strefa zgniotu
      let carForce = 0
      for (const node of body.nodes) {
        if (!node.solid || node.pos[2] > 2.2 || node.pos[2] < 0) continue
        if (Math.abs(node.pos[0] - car.center) > 0.9) continue
        const depth = car.position - node.pos[1]
        if (depth <= 0 || depth > 2) continue
        const push = depth * CAR_STIFFNESS / 8
        node.force[1] += push
        carForce += push
      }
      car.speed -= carForce / CAR_MASS * STEP
      car.position += car.speed * STEP
    }
    for (const node of body.nodes) {
      if (node.fixed) continue
      if (node.pos[2] < 0 && node.solid) node.force[2] += -node.pos[2] * 100000 - node.vel[2] * node.mass * 200
      for (let axis = 0; axis < 3; axis++) {
        node.vel[axis] += node.force[axis] / node.mass * STEP
        node.pos[axis] += node.vel[axis] * STEP
        if (!Number.isFinite(node.pos[axis])) throw new Error("simulation exploded")
      }
    }
  }
}

const cases = JSON.parse(fs.readFileSync(0, "utf8"))
let failures = 0
for (const item of cases) {
  let line = item.label.padEnd(24)
  try {
    const rest = loadBody(item.model, item.variables)
    simulate(rest, 2)
    const drift = Math.max(...rest.nodes.map(node => Math.hypot(...node.pos.map((value, axis) => value - node.start[axis]))))
    const brokenAtRest = rest.beams.some(beam => beam.broken)
    line += ` rest drift ${(drift * 1000).toFixed(1)} mm`
    if (drift > 0.05 || brokenAtRest) { failures++; line += " UNSTABLE" }
    for (const speed of [3, 8, 15, 30]) {
      const body = loadBody(item.model, item.variables)
      // uderzenie liczy tylko wezly, wiec auto celuje w najblizszy, a nie w przerwe miedzy nimi
      const center = Math.min(...body.nodes.filter(node => node.solid).map(node => Math.abs(node.pos[0])))
      const car = { position: -1.2, speed, center: center > 0.9 ? center : 0 }
      simulate(body, 1, car)
      const broken = body.beams.some(beam => beam.broken)
      const kmh = Math.round(speed * 3.6)
      line += ` | ${kmh} km/h: ${broken ? "breaks" : "holds"}, after ${Math.round(car.speed * 3.6)}`
      if (speed === 15 && !broken) { failures++; line += " UNBREAKABLE" }
    }
  } catch (error) {
    failures++
    line += " ERROR " + error.message
  }
  console.log(line)
}
process.exit(failures ? 1 : 0)
