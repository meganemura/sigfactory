# Reads rows with names of a real application. Keep them private; print only totals in public.
# Private: one row per untyped place with its origin, for the app in the folder.
require_relative "origins"
class Origins
  attr_reader :info
  def initialize(text, values, calls)
    super()
    setup(text, values, calls)
    @types = values.to_h { |v| [[v["kind"], *v["start"].values, *v["end"].values], v["type"]] }
    @callrows = calls.to_h { |c| [[c["method_name"], *c["start"].values, *c["end"].values], c] }
    @info = {}.compare_by_identity
  end
  def type(node) = (k = kind(node)) && @types[[k, *place(node)]]
end
class Origins
  # keep the node an origin ends at
  alias plain_found found
  def found(node)
    r = plain_found(node)
    @at = node if r && node.is_a?(Prism::CallNode) && r[0] == "method" && !(node.receiver && unsure?(node.receiver))
    r
  end
  def rows
    @nodes.each do |node|
      kind = kind(node) or next
      next unless state(node) == "untyped"
      @seen.clear; @at = nil
      what, name = start(node)
      at = @at if what == "method" && @at.is_a?(Prism::CallNode)
      c = at && @callrows[[at.name.to_s, *place(at)]]
      r = at&.receiver
      yield({ kind:, mname: (node.name.to_s if node.is_a?(Prism::CallNode)), nargs: (node.arguments&.arguments&.size.to_i if node.is_a?(Prism::CallNode)), line: node.location.start_line, dropped: (node.is_a?(Prism::CallNode) && dropped?(node)), what:, name:, at: at&.location&.start_line,
        recv: at && (r ? (kind(r) ? "#{state(r)}" : r.class.name.sub("Prism::","")) : "self"), recv_type: r && type(r), call: c && c.reject { |k, _| %w[start end].include?(k) }, src: at&.slice&.lines&.first&.strip&.slice(0, 120),
        self_at: node.equal?(at), infrom: (at && holder(at).class.name) })
    end
  end
end
module DumpIt
  def stats(_paths, json:, frozen:, evidence:)
    project, facts, = prepare(frozen: true)
    changed, = project.send(:checked_inputs)
    folders = Sigfactory::TypeBreakdown.folders(facts.inputs.patterns).map { "#{_1}/" }
    own = facts.namespaces.map { _1.name.delete_prefix("::") }.to_set
    args = [*%w[check --format=json --values --calls --validate=skip --severity-level=hint --with-fixes --exact-joins], *ENV["XFLAGS"].to_s.split]
    files = JSON.parse(project.send(:check_text, changed, args)).fetch("files").select { _1["kind"] == "ruby" && _1["path"].end_with?(".rb") && _1["path"].start_with?(*folders) && File.file?(_1["path"]) }
    tot = Hash.new(0)
    files.each do |f|
      (f["values"] || []).each { |v| next if ValueCoverage::LITERALS.include?(v["kind"]) || (v["kind"] == "constant" && v["type"].to_s.start_with?("singleton(")); tot[v["state"]] += 1 }
      next unless f["values"]
      Origins.new(project.send(:source, f["path"]), f["values"], f["calls"] || []).rows { |r| @out.puts JSON.generate(r.merge(path: f["path"], own: r[:what] == "method" && own.include?(r[:name].delete_prefix("::").split(/[#.]/).first))) }
    end
    warn tot.inspect
    0
  end
end
Sigfactory::CLI.prepend(DumpIt)
exit Sigfactory::CLI.new.run(["stats"])
