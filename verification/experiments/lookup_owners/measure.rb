# frozen_string_literal: true

require_relative "policy"

# Only for the generated classes. They have no ancestors defining these
# overrides before the class, no reopenings and no singleton methods.
class FixtureTrial < LookupTrial
  private

  def translate_class(node, nesting)
    saved = @bodies
    @bodies = Array(node.body&.body).grep(Prism::DefNode).to_h { |d| [d.name, Array(d.body&.body)] }
    super
  ensure
    @bodies = saved
  end

  def hold?(node)
    return false unless super
    return true unless node.receiver.nil? || Prism::SelfNode === node.receiver

    lookup = @bodies.fetch(node.name, [])
    call = @bodies.fetch(:call, [])
    !(lookup.one? && Prism::SelfNode === lookup.first && call.one? && Prism::NilNode === call.first)
  end
end

def sources(lookup, target, explicit, unrelated)
  receiver = explicit ? "self." : ""
  arg = { literal: ":instance_variable_set", local: "key", override: ":instance_variable_set", control: ":amount" }.fetch(target)
  args = target == :control ? "" : ':@price, "pear"'
  override = if target == :override
               "def #{lookup}(name) = self\n  def call(*args) = nil"
             else
               ""
             end
  shop = <<~SRC
    class Shop
      #{override}
      def update
        @price = 7
        key = :instance_variable_set
        #{receiver}#{lookup}(#{arg}).call(#{args})
      end
      def amount
        @price
      end
    end
  SRC
  names = [lookup, :call].each_with_index.filter_map { |name, i| name if unrelated[i] == 1 }
  defs = names.map { |name| "def #{name}(*args) = 1" }
  [shop, "class Other\n#{defs.join("\n")}\nend\n"]
end

checker = Sigfactory::Semantics::IvarChecker.new
plans = []
expected = {}
shapes = %i[method public_method].product(%i[literal local control override], [false, true], (0..3).to_a)
shapes.each do |lookup, target, explicit, unrelated|
  texts = sources(lookup, target, explicit, unrelated)
  scope = Module.new
  texts.each { |text| scope.module_eval(text) }
  shop = scope.const_get(:Shop).new
  shop.update
  raise unless shop.amount == (%i[control override].include?(target) ? 7 : "pear")

  [[], GAMMA].product(POLICIES + [:fixture]).each do |gamma, policy|
    t = policy == :fixture ? FixtureTrial.new(policy: :pair, hypotheses: gamma) : translator(policy, gamma)
    program = t.translate_files(texts)
    plan = checker.build_result_plan(program, hypotheses: gamma, translator: t)
    id = plans.size.to_s
    plans << plan.merge("id" => id)
    expected[id] = [policy, target, gamma.size, lookup, shop.amount == 7 ? "int" : "str"]
  end
end

counts = Hash.new(0)
rows = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => plans).fetch("plans")
rows.each do |row|
  policy, target, size, lookup, kind = expected.delete(row.fetch("id"))
  result = row.fetch("results").find { |r| r["klass"] == "Shop" && r["method"] == "amount" }
  types = result.fetch("types")
  status = if types.nil? then :unknown
           elsif types.include?(kind) then :covered
           else :missed
           end
  counts[[policy, target, size, lookup, status]] += 1
end
raise unless expected.empty?

summary = Hash.new(0)
counts.each do |(policy, target, _size, _lookup, status), count|
  group = %i[literal local].include?(target) ? :write : target
  summary[[policy, group, status]] += count
end
summary.sort.each { |key, n| puts "#{key.join(' ')} #{n}" }
