# frozen_string_literal: true

require "prism"
require "rbs"
require "set"

# Global names agree with the conservative, owner-independent Lean invariant.
# Only count a field once, in its sole direct writing class.
class Inventory
  TAGS = {
    bool: %i[nil? empty? present? blank? is_a? kind_of? instance_of? equal? eql? == != ! include? start_with? end_with? match?],
    str: %i[to_s inspect], int: %i[to_i length size]
  }.freeze
  RBS_TYPE = { int: "::Integer", str: "::String", bool: "bool", sym: "::Symbol" }.freeze
  Row = Data.define(:owner, :name, :kind, :stores) do
    def type = RBS_TYPE.fetch(kind)
    def sites = stores.filter_map(&:last)
  end

  attr_reader :writes, :blocked, :defined

  def initialize
    @writes = Hash.new { |h, k| h[k] = [] }
    @blocked = Set.new
    @defined = Set.new
  end

  # An ambiguous lexical owner vetoes all assignments of the affected name.
  def scan(node, owner = nil, scope = :top)
    case node
    when Prism::ClassNode, Prism::ModuleNode
      raw = node.constant_path.slice
      if %i[class module top].include?(scope) && !(owner && raw.include?("::") && !raw.start_with?("::"))
        owner = raw.start_with?("::") ? raw.delete_prefix("::") : [owner, raw].compact.join("::")
        scope = node.is_a?(Prism::ClassNode) ? :class : :module
      else
        scope = :unknown
      end
    when Prism::DefNode
      defined << node.name
      scope = scope == :class && node.receiver.nil? ? :instance : :unknown
    when Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode
      scope = :unknown
    when Prism::InstanceVariableWriteNode
      writes[node.name] << [scope == :instance ? owner : nil, node.value]
    when Prism::CallNode
      if %i[attr_writer attr_accessor attr instance_variable_set remove_instance_variable].include?(node.name)
        (node.arguments&.arguments || []).each do |arg|
          next unless arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)

          blocked << :"@#{arg.unescaped.delete_prefix("@")}"
        end
      end
    else
      if node.class.name.start_with?("Prism::InstanceVariable") && !node.is_a?(Prism::InstanceVariableReadNode)
        blocked << node.name
      end
    end
    node.compact_child_nodes.each { scan(_1, owner, scope) }
  end

  def self.read(path)
    inventory = new
    files = Dir.glob(File.join(path, "app/**/*.rb")).sort
    raise "empty input" if files.empty?

    files.each do |file|
      parsed = Prism.parse_file(file)
      raise "unparsed input" unless parsed.success? && !parsed.data_loc

      inventory.scan(parsed.value)
    end
    inventory
  end

  def classify(node)
    case node
    when Prism::IntegerNode then [:int, nil]
    when Prism::StringNode then [:str, nil]
    when Prism::SymbolNode then [:sym, nil]
    when Prism::TrueNode, Prism::FalseNode then [:bool, nil]
    when Prism::NilNode then [:nil, nil]
    when Prism::CallNode
      return if node.safe_navigation? || node.block || defined.include?(node.name)

      kind = TAGS.find { |_, names| names.include?(node.name) }&.first
      [kind, node.name] if kind
    end
  end

  def decision(name, entries)
    owners = entries.map(&:first).uniq
    return :writer if blocked.include?(name)
    return :owner unless owners.one? && owners.first
    return :syntax unless /\A[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(owners.first) && /\A@\w+\z/.match?(name.to_s)

    types = entries.map { |_, node| classify(node) }
    return :rhs if types.any?(&:nil?)

    non_nil = types.map(&:first).uniq - [:nil]
    return :union unless non_nil.one?

    Row.new(owners.first, name, non_nil.first, types)
  end

  def decisions = writes.map { |name, entries| decision(name, entries) }
  def rows = decisions.grep(Row)

end

# For each field, check each write, conditional on safe nested effects in a
# call's receiver and arguments. Never assume a value of the field itself.
class FieldEvidence
  def initialize(rows)
    @rows = rows
  end

  def write_rbs(path, subset)
    parents = subset.flat_map do |row|
      parts = row.owner.split("::")
      (1...parts.size).map { parts.first(_1).join("::") }
    end
    text = (parents.uniq - subset.map(&:owner)).map { "module #{_1}\nend\n" }.join
    subset.group_by(&:owner).each do |owner, rows|
      text << "class #{owner}\n"
      rows.each { text << "  #{_1.name}: #{_1.type}?\n" }
      text << "end\n"
    end
    File.write(path, text)
    written = RBS::Parser.parse_signature(File.read(path)).last.flat_map do |decl|
      decl.members.map { |m| [decl.name.to_s, m.name, m.type.to_s] }
    end
    raise "RBS mismatch" unless written.sort == subset.map { [_1.owner, _1.name, "#{_1.type}?"] }.sort

    written.size
  end

  def write_lean(path)
    File.open(path, "w") do |f|
      f.puts "import Fields", "open Sigfactory.CoreRuby TableClosure TableClosure.Fields"
      @rows.each_with_index do |row, i|
        field = "field#{i}"
        site = ->(j, name) { "[#{name.to_s.dump}, \"#{i}.#{j}\"]" }
        law = row.stores.each_with_index.filter_map do |(kind, name), j|
          "(h = #{site.call(j, name)} ∧ t = .#{kind})" if name
        end
        contracts = law.empty? ? "fun _ _ => False" : "fun h t => #{law.join(" ∨ ")}"
        f.puts "def #{field} : Field := ⟨#{row.name.to_s.dump}, #{row.type.dump}, #{contracts}⟩"
        row.stores.each_with_index do |(kind, name), j|
          typed = kind == :nil ? ".inl rfl" : ".inr rfl"
          if name
            f.puts <<~LEAN
              example {r a} (hr : SafeOpt #{field} r) (ha : SafeList #{field} a) :
                  Safe #{field} (.ivarWrite #{row.name.to_s.dump} (.ext #{site.call(j, name)} r a none)) := by
                rw [Safe, Safe, SafeOpt]
                exact ⟨⟨hr, ha, trivial⟩, fun _ => ⟨.#{kind}, .ext (by simp [#{field}]), #{typed}⟩⟩
            LEAN
          else
            f.puts <<~LEAN
              example : Safe #{field} (.ivarWrite #{row.name.to_s.dump} (.lit .#{kind})) := by
                simp only [Safe]
                exact ⟨trivial, fun _ => ⟨.#{kind}, .lit, #{typed}⟩⟩
            LEAN
          end
        end
      end
    end
  end

  def write(dir)
    write_lean(File.join(dir, "Stores.lean"))
    keys = Inventory::TAGS.keys
    (0..keys.size).each do |n|
      keys.combination(n).each do |enabled|
        subset = @rows.select { |row| row.sites.empty? || enabled.include?(row.kind) }
        label = enabled.empty? ? "literal" : enabled.join("+")
        count = write_rbs(File.join(dir, "#{label}.rbs"), subset)
        puts "#{label} #{count} rows, #{subset.sum { _1.stores.size }} writes, #{subset.sum { _1.sites.size }} protocol sites"
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  dir = ARGV.shift
  Dir.mkdir(dir, 0o700)
  ARGV.each do |root|
    inventory = Inventory.read(root)
    folder = File.join(dir, File.basename(root))
    Dir.mkdir(folder, 0o700)
    puts "#{File.basename(root)} direct names #{inventory.writes.size}, first veto #{inventory.decisions.grep(Symbol).tally}"
    FieldEvidence.new(inventory.rows).write(folder)
  end
end
