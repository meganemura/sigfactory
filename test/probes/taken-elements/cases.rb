# frozen_string_literal: true

# A collection that takes in a value the checker knows nothing of, and is
# read after it. x is untyped, and holds a Symbol at run time. The checker
# lets an untyped value into any element type and keeps the type.
FORMS = [
  "@t = Set[1]; @t |= [x]; @t.to_a.last",
  "s = Set[1]; s |= [2]; s.to_a.last",
  "l = [1]; l += [x]; l.last",
  "l = [1]; l += [2]; l.last",
  "l = [1]; l |= [x]; l.last",
  "l = 1; l += 2; l",
  "s = Set[1]; s.merge([x]); s.to_a.last",
  "s = Set[1]; t = (s ^= [x]); t.to_a.last",
  "s = Set[1]; s &&= s | [x]; s.to_a.last",
  "s = Set[1]; s = s.union([x]); s.to_a.last",
  "s = Set[1]; s.replace([x]); s.first",
  "Set[1].send(:|, [x]).to_a.last",
  "s = Set[1]; [x].each { |a| s |= [a] }; s.to_a.last",
  "[1].fill(0) { x }.first",
  "[1].fill(0, 1) { x }.first",
  "{ a: 1 }.merge!({ a: 2 }) { x }.values.first",
  "{ a: 1 }.transform_keys!({ a: x }).keys.first",
  "{ a: 1 }.transform_values!(&x)[:a]",
  "[1].map!(&:to_s).first",
  "[1].map! { |a| a + 1 }.first",
  "Set[1].replace([x]).first",
  "[1].tally({ x => 1 }).keys.first",
  "[1].reduce { x }",
  "[1, 2].reduce { x }",
  "[1, 2].inject { x }",
  "Set[1].merge([1], [x]).to_a.last",
  "Set[1].merge(Set[1]).to_a.last",
  "(Set[1] | [2]).to_a.last",
  "[1].sort_by! { x }.first",
  "(Set[1] - [x]).first",
  "(Set[1] & [x]).first",
  "s = Set[1]; (s | [x]).to_a.last",
  "s = Set[1]; s |= [x]; s.to_a.last",
  "s = Set[1]; s += [x]; s.to_a.last",
  "l = [1]; l.map! { x }; l.first",
  "l = [1]; l.map! { x }.first",
  "[1].map! { x }.first",
  "[1].collect! { x }.first",
  "l = [1]; l.fill { x }; l.first",
  "[1].fill { x }.first",
  "[1].fill(x).first",
  "{ a: 1 }.transform_values! { x }[:a]",
  "{ a: 1 }.transform_values! { x }.values.first",
  "(Set[1] | [x]).to_a.last",
  "(Set[1] | Set[x]).to_a.last",
  "(Set[1] + [x]).to_a.last",
  "Set[1].merge([x]).to_a.last",
  "Set[1].union([x]).to_a.last",
  "Set[1].add(x).to_a.last",
  "(Set[1] << x).to_a.last",
  "Set[1].add?(x).to_a.last",
  "(Set[1] ^ [x]).to_a.last",
  "Set[1].map! { x }.first",
  "Set[1].collect! { x }.first",
  "([1] | [x]).last",
  "([1] + [x]).last",
  "[1].concat([x]).last",
  "[1].union([x]).last",
  "[1].push(x).last",
  "([1] << x).last",
  "[1].unshift(x).first",
  "[1].insert(0, x).first",
  "[1].replace([x]).first",
  "{ a: 1 }.merge({ a: x })[:a]",
  "{ a: 1 }.merge!({ a: x })[:a]",
  "{ a: 1 }.update({ a: x })[:a]",
  "{ a: 1 }.replace({ a: x })[:a]",
  "{ a: 1 }.store(:b, x)",
  "{ a: 1 }.merge({ a: 2 }) { x }[:a]",
  "{ a: 1 }.merge!({ a: 2 }) { x }[:a]",
  "{ a: 1 }.transform_keys! { x }.keys.first",
  "{ a: 1 }.transform_keys { x }.keys.first",
  "{ a: 1 }.fetch(:b, x)",
  "{ a: 1 }.fetch(:b) { x }",
  "{ a: 1 }.dig(:a)",
  "[1].zip([x]).first.last",
  "[1].product([x]).first.last",
  "[1].fetch(3, x)",
  "[1].fetch(3) { x }",
  "[1].inject(x) { |a, b| a }",
  "Hash.new(x).merge({ a: 1 })[:b]",
  "h = Hash.new(1); h.default = x; h[:z]",
  "h = { a: 1 }; h.default = x; h[:z]",
  "{ a: 1 }.compare_by_identity[:a]",
  "[1].tap { |l| l << x }.last",
  "[1].dup.push(x).last",
  "[1].map(&:itself).push(x).last",
  "[1].each_with_object([1]) { |a, m| m << x }.last",
  "[1].each_with_object({ a: 1 }) { |a, m| m[:a] = x }[:a]",
  "[1].flat_map { |a| [a, x] }.last",
  "[1].sum(x)",
  "[[1]].each { |l| l << x }.first.last",
  "[1].append(x).last",
  "[1].prepend(x).first",
  "Set.new([1]) { |a| x }.first",
  "[1].to_set.add(x).to_a.last",
  "[1].to_set { x }.first",
  "[1].to_h { |a| [a, x] }[1]",
  "[1, x].max",
  "[1, x].first(2).last",
  "[1].cycle.first(1).push(x).last",
  "Array.new(1) { x }.first",
  "Array.new(1, x).first",
  "[1].then { |l| l << x }.last",
  "[1].freeze.then { x }"
].freeze

# The same with a value of a known type that the checker refuses, with no
# word in the type it gives the call.
REFUSED = [
  "(Set[1] | [other]).to_a.last", "(Set[1] + [other]).to_a.last", "(Set[1] ^ [other]).to_a.last", "Set[1].union([other]).to_a.last", "Set[1].merge([other]).to_a.last",
  "s = Set[1]; s.merge([other]); s.to_a.last", "Set[1].merge(*[[other]]).to_a.last", "Set[1].replace([other]).to_a.last", "s = Set[1]; s |= [other]; s.to_a.last", "([1] | [other]).last"
].freeze

CASES = (FORMS + REFUSED).map do |form|
  [form, <<~RUBY, "Q.new.get(:sym)", "Q#get"]
    class Q
      def get(x)
        #{form}
      end

      def other = [:sym].sample
    end
  RUBY
end.freeze
