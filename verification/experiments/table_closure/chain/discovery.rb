# frozen_string_literal: true

module Chain
  module Discovery
    class Shop < Array
      attr_accessor :field
      def where(*) = to_a
    end

    class Custom < Shop
      def map(*) = Escape.new
      def where(*) = Escape.new
    end

    class Escape
      def join = false
      def first = false
    end

    class Changed < Array
      def join = false
      def first = false
    end

    class Item; end
    class Ticket; end

    FLAGS = %i[producer ordinary consumer rows].freeze
    ATOMS = %i[receiver argument element string nil array].freeze
    FORMS = ATOMS.combination(1).to_a + ATOMS.combination(2).to_a
    Row = Struct.new(:missing, :size, :tags, :result)

    module_function

    def samples(task, held: false)
      klass = held ? Ticket : Item
      values = held ? [42, :sale, [1]] : [nil, false, "x"]
      (0...16).to_a.product(held ? [2, 3] : [0, 1], values).map do |bits, size, arg|
        missing = FLAGS.select.with_index { |_, i| bits[i] == 1 }
        shop = (missing.include?(:producer) ? Custom : Shop).new
        shop.field = missing.include?(:rows) ? false : klass.new
        size.times { shop << shop.field }
        mid = if task == :join
                shop.map do
                  break Escape.new if missing.include?(:ordinary)
                  arg
                end
              else
                shop.where(arg)
              end
        mid = Changed.new(mid) if missing.include?(:consumer) && mid.is_a?(Array)
        tags = { receiver: shop.class, argument: arg.class, element: klass,
                 string: String, nil: NilClass, array: Array }
        Row.new(missing, size, tags, mid.public_send(task).class)
      end.sort_by { |r| [r.size, r.missing.length] }
    end

    def counter(rows, form, guards)
      rows.find { |r| (guards & r.missing).empty? && !r.tags.values_at(*form).include?(r.result) }
    end

    def discover(rows, form, guards = [], seen = {})
      return [] if seen[guards]
      seen[guards] = true
      bad = counter(rows, form, guards)
      return [guards] unless bad
      bad.missing.flat_map { |g| discover(rows, form, FLAGS & (guards + [g]), seen) }
    end

    def solve(rows)
      raise "Missing positive control" unless rows.any? { _1.missing.empty? }
      rules = FORMS.flat_map { |form| discover(rows, form).map { |guards| [form, guards] } }
      rules.reject do |f, g|
        rules.any? { |a, b| [f, g] != [a, b] && (a - f).empty? && (b - g).empty? }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  d = Chain::Discovery
  %i[join first].each do |task|
    rows = d.samples(task)
    held = d.samples(task, held: true)
    d.solve(rows).each do |form, guards|
      witnesses = [1, 2].flat_map { guards.combination(_1).to_a }.to_h do |drop|
        bad = d.counter(rows, form, guards - drop)
        [drop, bad && [bad.size, bad.missing, bad.result]]
      end
      p task: task, form: form, guards: guards, witnesses: witnesses,
        held_failures: held.count { d.counter([_1], form, guards) }
    end
  end
end
