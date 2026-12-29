# frozen_string_literal: true

# Start with all five supported spellings for each method name. A candidate
# disappears as soon as one definition cannot justify it in the preceding
# table. Compare this descending pass with the ground-up writer.
require_relative "measure"

class Ceiling
  def initialize(plan, shadowed)
    @queries = plan.fetch("queries")
    @owners = plan.fetch("program").fetch("classes").group_by { _1.fetch("name") }.transform_values do |definitions|
      definitions.flat_map { _1.fetch("methods") }.group_by { _1.fetch("name") }
    end
    @groups = Hash.new { |h, name| h[name] = [] }
    @owners.each do |owner, methods|
      methods.each do |name, defs|
        next unless /\A[a-z_]\w*[?!]?\z/.match?(name) && !shadowed.include?(name)

        defs.each { @groups[name] << [owner, _1.fetch("body")] }
      end
    end
  end

  def supported?(owner, e, t, live, reasons)
    case e.fetch("tag")
    when "lit"
      return true if e.fetch("ty") == t
      reasons << (TYPES.key?(e.fetch("ty")) ? :other_literal : :unknown_or_unrenderable)
    when "seq"
      items = e.fetch("exprs")
      return supported?(owner, items.last, t, live, reasons) unless items.empty?
      return true if t == "nil"
      reasons << :other_literal
    when "ivar_write" then return supported?(owner, e.fetch("rhs"), t, live, reasons)
    when "branch"
      a = supported?(owner, e.fetch("then"), t, live, reasons)
      b = supported?(owner, e.fetch("else"), t, live, reasons)
      return a && b
    when "ext"
      return true if e.fetch("hyps").first == t
      reasons << :other_protocol
    when "call"
      name = e.fetch("name")
      if e["recv"]
        reasons << :explicit_receiver
      elsif !@owners.fetch(owner).key?(name)
        reasons << :no_local_definition
      elsif live.include?(name)
        return true
      else
        reasons << :callee_rejected
      end
    when "havoc", "havoc_at" then reasons << :unmodeled
    else reasons << e.fetch("tag").to_sym
    end
    false
  end

  def run(ground)
    possible = Hash.new { |h, key| h[key] = [] }
    blocked = Hash.new { |h, k| h[k] = Set.new }
    TYPES.each do |tag, spelling|
      live = @groups.keys.to_set
      loop do
        smaller = live.select do |name|
          @groups.fetch(name).all? { |owner, body| supported?(owner, body, tag, live, []) }
        end.to_set
        break if smaller == live
        live = smaller
      end
      @queries.each do |q|
        owner, canonical, name = q.values_at("klass", "canon", "method")
        key = [owner, name]
        defs = @owners.fetch(canonical).fetch(name, [])
        if name == "initialize" || !/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(owner) ||
           !/\A[a-z_]\w*[?!]?\z/.match?(name) || !defs.one?
          blocked[key] << :shape_or_identity
        elsif supported?(canonical, defs.first.fetch("body"), tag, live, blocked[key])
          possible[key] << spelling
        end
      end
    end
    raise "Ground solution outside ceiling" unless ground.all? { |key, type| possible.fetch(key).include?(type) }

    possible.each_key { blocked.delete(_1) }
    raise "Lost a query" unless possible.size + blocked.size == @queries.size

    causes = blocked.values.map do |set|
      structural = set - %i[other_literal other_protocol]
      structural.empty? ? [:conflicting_branches] : structural.to_a
    end
    puts "ground #{ground.size}, ceiling #{possible.size}, ambiguous #{possible.count { |_, ts| ts.size > 1 }}, remaining #{blocked.size}"
    puts "all #{causes.flatten.tally.sort_by { -_2 }.to_h}"
    puts "sole #{causes.select(&:one?).flatten.tally.sort_by { -_2 }.to_h}"
  end
end

ARGV.each do |root|
  source = Input.read(root)
  translator = Protocols.new(hypotheses: [])
  translator.enabled = %w[bool str int]
  plan = IvarChecker.new.build_result_plan(translator.translate(source), hypotheses: [], translator: translator)
  hidden = translator.body_names.values.reduce(Set.new, :|)
  puts File.basename(root)
  Ceiling.new(plan, hidden).run(solve(plan, true, hidden).first)
end
