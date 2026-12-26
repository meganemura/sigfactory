# frozen_string_literal: true

# Compare the two literal readers over source, without booting the program.
# Count only unique method parameters that change a default decision.
require "sigfactory"
require "json"

paths = Dir["{app,lib}/**/*.rb"].sort
texts = paths.to_h { [_1, Sigfactory::Inputs.text(_1)] }
abort "no sources" if texts.empty?
methods = Sigfactory::Needs.defs(texts)
defaults = Sigfactory::Parameters.defaults(methods)
rows = methods.flat_map do |key, defs|
  next [] unless defs.size == 1

  owner, side, name = key.match(/\A(.+)([#.])([^#.]+)\z/)&.captures
  next [] unless name

  name = "self.#{name}" if side == "."
  Sigfactory::Parameters.optional(defs.first.node).map do |parameter, expr|
    id = [owner, name, parameter.to_s]
    [id, expr.type, defaults[id]]
  end
end
abort "duplicate parameter" unless rows.map(&:first).uniq.size == rows.size
puts JSON.generate(rows)
