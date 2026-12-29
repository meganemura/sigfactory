# Run in a fresh process, never together with rank.rb's diagnostic translator.
require_relative "input"
require "rbs"
require_relative "certificate"
require_relative "../../semantics/ivar_checker"
include Sigfactory::Semantics

TYPES = { "int" => "::Integer", "str" => "::String", "sym" => "::Symbol", "bool" => "bool", "nil" => "nil" }.freeze
# Give a distinct tag to each primitive protocol. No type comes from a trace.
class Protocols < Translator
  attr_accessor :enabled
  def classified = @classified ||= {}

  def value_exact?(node)
    return false if node.is_a?(Prism::CallNode) && node.safe_navigation?

    super
  end

  def collect_body_names(node, owner)
    if node.is_a?(Prism::DefNode) && !node.receiver
      @body_names[owner] << node.name.to_s
    elsif node.is_a?(Prism::AliasMethodNode)
      @body_names[owner] << literal_sym_or_str(node.new_name)
    end
    super
  end

  def translate_call(node, nesting)
    base = super
    return base if node.safe_navigation? || node.block || @defined_methods.include?(node.name)
    return base unless base.is_a?(Call) || base.is_a?(Ext) || (base.is_a?(Havoc) && base.reason.start_with?("unlisted_call:"))

    kind = case node.name
           when :nil?, :empty?, :present?, :blank?, :is_a?, :kind_of?, :instance_of?, :equal?, :eql?, :==, :!=, :!, :include?, :start_with?, :end_with?, :match?
             "bool"
           when :to_s, :inspect then "str"
           when :to_i, :length, :size then "int"
           end
    return base unless enabled.include?(kind)

    recv = node.receiver && translate_node(node.receiver, nesting)
    args = node.arguments ? node.arguments.arguments.map { translate_node(_1, nesting) } : []
    site = "#{node.location.start_offset}:#{node.location.end_offset}"
    classified[site] = [kind, node.name, node.location.start_line]
    Ext.new(hyps: [kind, site], recv: recv, args: args, blk: nil)
  end
end

def infer(e, rows, edges)
  return unless e
  case e["tag"]
  when "lit" then TYPES[e["ty"]]
  when "ivar_write" then infer(e["rhs"], rows, edges)
  when "seq" then e["exprs"].empty? ? "nil" : infer(e["exprs"].last, rows, edges)
  when "branch"
    a = infer(e["then"], rows, edges)
    a if a && a == infer(e["else"], rows, edges)
  when "ext" then TYPES[e.fetch("hyps").first]
  when "call"
    if e["recv"].nil? && rows.key?(e["name"])
      edges << e["name"]
      rows.fetch(e["name"])
    end
  end
end

# Seed only from finite derivations. A cycle with no ground type stays out.
def solve(plan, calls, shadowed)
  classes = plan.fetch("program").fetch("classes")
  methods_by_owner = classes.group_by { _1.fetch("name") }.transform_values do |definitions|
    definitions.flat_map { _1.fetch("methods") }.group_by { _1.fetch("name") }
  end
  groups = Hash.new { |h, k| h[k] = [] }
  methods_by_owner.each do |owner, named|
    named.each { |name, bodies| bodies.each { |body| groups[name] << [owner, body.fetch("body")] } }
  end
  rows = {}
  if calls
    loop do
      old = rows.size
      groups.each do |name, methods|
        next if shadowed.include?(name)
        next unless /\A[a-z_]\w*[?!]?\z/.match?(name)

        types = methods.map do |owner, body|
          edges = []
          type = infer(body, rows, edges)
          type if edges.all? { methods_by_owner.fetch(owner).key?(_1) }
        end.uniq
        rows[name] = types.first if types.one? && types.first
      end
      break if old == rows.size
    end
  end
  used = []
  result = {}
  bodies = {}
  plan.fetch("queries").each do |q|
    owner, name = q.values_at("klass", "method")
    next unless /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(owner) && /\A[a-z_]\w*[?!]?\z/.match?(name)
    next if name == "initialize"
    methods = methods_by_owner.fetch(q["canon"]).fetch(name, [])
    next unless methods.one?
    edges = []
    type = infer(methods.first.fetch("body"), rows, edges)
    next unless type
    next unless edges.all? { methods_by_owner.fetch(q["canon"]).key?(_1) }
    result[[owner, name]] = type
    bodies[[owner, name]] = methods.first.fetch("body")
    used.concat(edges)
  end
  used.uniq!
  used.each do |n|
    groups.fetch(n).each do |_, body|
      edges = []
      raise unless infer(body, rows, edges) == rows.fetch(n)
      used.concat(edges - used).uniq!
    end
  end
  cert = Certificate.new(rows.slice(*used))
  result.each { |key, type| cert.add(bodies.fetch(key), type) }
  used.each { |name| groups.fetch(name).each { cert.add(_2, rows.fetch(name)) } }
  [result, used, cert]
end

if $PROGRAM_NAME == __FILE__
  dest = ARGV.shift
  Dir.mkdir(dest, 0700)
  ARGV.each do |root|
    src = Input.read(root)
    hs = []
    %w[bool str int].then { |a| (0..3).flat_map { a.combination(_1).to_a } }.each do |enabled|
      tr = Protocols.new(hypotheses: hs)
      tr.enabled = enabled
      plan = IvarChecker.new.build_result_plan(tr.translate(src), hypotheses: hs, translator: tr)
      [false, true].each do |calls|
        results, used, cert = solve(plan, calls, tr.body_names.values.reduce(Set.new, :|))
        label = [File.basename(root), enabled.join("+"), calls].join("-")
        rbs = results.map { |(owner, name), ty| "class #{owner}\n  def #{name}: (*untyped, **untyped) -> #{ty}\nend\n" }.join
        owners = results.keys.map(&:first).uniq
        parents = owners.flat_map do |owner|
          parts = owner.split("::")
          (1...parts.size).map { parts.first(_1).join("::") }
        end
        rbs = (parents.uniq - owners).map { "module #{_1}\nend\n" }.join + rbs
        cert.write(File.join(dest, "#{label}.lean"))
        path = File.join(dest, "#{label}.rbs")
        File.write(path, rbs)
        parsed = RBS::Parser.parse_signature(File.read(path)).last.flat_map do |decl|
          decl.members.map do |member|
            [[decl.name.to_s, member.name.to_s], member.overloads.fetch(0).method_type.type.return_type.to_s]
          end
        end
        count = parsed.size
        raise "RBS diverged from the checked table" unless count == results.size && parsed.to_h == results
        puts "#{label} #{count}/#{plan["queries"].size} dispatch names #{used.size} sites #{cert.sites.size}"
      end
    end
  end
end
