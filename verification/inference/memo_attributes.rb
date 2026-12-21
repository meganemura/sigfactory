# frozen_string_literal: true

require_relative "memo_receivers"

class MemoAttributes
  def initialize
    @known = {}.compare_by_identity
  end

  def index(tree)
    MemoConstructor.nodes(tree).grep(Prism::ClassNode).each do |klass|
      next unless klass.body.is_a?(Prism::StatementsNode)
      klass.body.body.each_cons(2) do |assignment, call|
        next unless assignment.is_a?(Prism::ConstantWriteNode) && assignment.value.is_a?(Prism::ArrayNode)
        next unless call.is_a?(Prism::CallNode) && !call.receiver && !call.block &&
                    %i[attr_writer attr_accessor].include?(call.name)
        args = call.arguments&.arguments
        next unless args&.one? && args.first.is_a?(Prism::SplatNode)
        read = args.first.expression
        next unless read.is_a?(Prism::ConstantReadNode) && read.name == assignment.name
        items = assignment.value.elements
        next unless items.all? { _1.is_a?(Prism::SymbolNode) && /\A[a-zA-Z_]\w*\z/.match?(_1.unescaped) }
        @known[args.first] = items.map { "@#{_1.unescaped}" }
      end
    end
  end

  def expand(arg) = @known[arg]

  def verify(rows)
    return if rows.empty? || @known.empty?
    ids = {}
    names = @known.values.flatten
    list = names.map { |name| ids[name] ||= ids.size }
    code = +"import MemoAttributes\nopen MemoAttributes MemoWrites\n"
    rows.each_with_index do |(_, _, name, _, reasons), i|
      id = ids[name] ||= ids.size
      conflict = names.include?(name)
      raise "lost setter" if conflict && !reasons.include?(:setter)
      code << "def proof#{i} (m : Nat) := outcome m #{list.inspect} #{id}\n"
      code << "example : closed (writes #{list.inspect} #{id}) = #{!conflict} := by decide\n"
    end
    Constructor.verify(code, models: VerifiedChanges::MethodInputs::MODELS +
      ["NilGuard", VerifiedChanges::Truthiness::FLOW, "Truthiness", "MemoResult", "MemoConstructor", "MemoWrites", "MemoAttributes"])
  end

  def self.scan(texts, external = {})
    attributes = new
    receivers = MemoReceivers.new(external)
    rows = MemoWrites.scan(texts, receivers, attributes)
    receivers.verify
    attributes.verify(rows)
    MemoWrites.check(rows)
    rows
  end
end

if $PROGRAM_NAME == __FILE__
  require "active_record"
  raise unless ActiveRecord::Base.superclass.equal?(Object)
  puts JSON.pretty_generate(ARGV.map do |root|
    texts = Dir.glob("{app,lib}/**/*.rb", base: root).to_h { |p| [p, File.read(File.join(root, p))] }
    rows = MemoAttributes.scan(texts, { "ActiveRecord::Base" => nil })
    { app: File.basename(root), candidates: rows.size, reasons: rows.flat_map(&:last).tally,
      clean: rows.count { _1.last.empty? } }
  end)
end
