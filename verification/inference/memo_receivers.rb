# frozen_string_literal: true

require_relative "memo_writes"

class MemoReceivers
  def initialize(external = {})
    @external = external
    @definitions = Hash.new { |h, k| h[k] = [] }
    @owners = {}.compare_by_identity
    @pairs = []
  end

  # Module nesting qualifies class names but never assigns an owner to module methods.
  def index(tree)
    index_body(tree.statements, "")
  end

  def index_body(body, prefix)
    return unless body.is_a?(Prism::StatementsNode)
    body.body.grep(Prism::ModuleNode).each do |mod|
      part = mod.constant_path.slice
      index_body(mod.body, "#{prefix}#{part}::") if constant?(part)
    end
    body.body.grep(Prism::ClassNode).each do |klass|
      name = prefix + klass.constant_path.slice
      parent = klass.superclass&.slice
      @definitions[name] << (parent && !prefix.empty? ? :unknown : parent)
      next unless klass.body.is_a?(Prism::StatementsNode)
      klass.body.body.grep(Prism::DefNode).each do |method|
        next if method.receiver || !method.body.is_a?(Prism::StatementsNode)
        method.body.body.each { |stmt| @owners[stmt] = name }
      end
    end
  end

  def hierarchy
    @hierarchy ||= begin
      parents = @external.dup
      @definitions.each do |name, defs|
        parents.delete(name)
        next unless defs.size == 1 && constant?(name) && (defs.first.nil? || (defs.first.is_a?(String) && constant?(defs.first)))
        parents[name] = defs.first
      end
      Sigfactory::Receivers.hierarchy(parents: parents, modules: Set.new, mixins: {})
    end
  end

  def constant?(name)
    /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(name)
  end

  def separate?(read, write)
    a, b = @owners.values_at(read, write)
    return false unless a && b
    apart = !Sigfactory::Receivers.shared?(hierarchy, a, b)
    @pairs << [a, b, apart]
    apart
  end

  def verify
    return if @pairs.empty?
    ids = {}
    encode = lambda do |name|
      chain, rooted = Sigfactory::Receivers.ancestry(hierarchy.parents, name)
      numbers = chain.map { |n| ids[n] ||= ids.size }
      "⟨#{numbers.first}, #{numbers.inspect}, #{rooted}⟩"
    end
    code = +"import MemoReceivers\nopen MemoReceivers MemoWrites\n"
    @pairs.uniq.each_with_index do |(a, b, apart), i|
      code << "def a#{i} : Owner := #{encode.call(a)}\ndef b#{i} : Owner := #{encode.call(b)}\n"
      code << "example : closed (reduce a#{i} [b#{i}]) = #{apart} := by decide\n"
      code << "def disjoint#{i} := exclude a#{i} [b#{i}] (by decide) b#{i} (by simp)\n" if apart
    end
    Constructor.verify(code, models: VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness", "MemoResult", "MemoConstructor", "MemoWrites", "MemoReceivers"])
  end

  def self.scan(texts, external = {})
    probe = new(external)
    rows = MemoWrites.scan(texts, probe)
    probe.verify
    rows
  end
end

if $PROGRAM_NAME == __FILE__
  require "active_record"
  raise unless ActiveRecord::Base.superclass.equal?(Object)
  puts JSON.pretty_generate(ARGV.map do |root|
    texts = Dir.glob("{app,lib}/**/*.rb", base: root).to_h { |p| [p, File.read(File.join(root, p))] }
    rows = MemoReceivers.scan(texts, { "ActiveRecord::Base" => nil })
    MemoWrites.check(rows)
    { app: File.basename(root), candidates: rows.size, reasons: rows.flat_map(&:last).tally,
      clean: rows.count { _1.last.empty? } }
  end)
end
