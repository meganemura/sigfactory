# Soundness probes for methods defined by class-body loops over literal symbol
# arrays (Sigfactory::LoopMethods).
# [name, source, expression, target]
CASES = [
  [
    "basic predicate loop",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == name }
        end
        def done = paid?
      end
      [:open, :paid].each { |state| Order.new(state).done }
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "counterexample returning state or nil",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state if @state == name }
        end
        def done = paid?
      end
      [:open, :paid].each { |state| Order.new(state).done }
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "define_method overwritten inside class",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == name }
        end
        define_method(:paid?) { 1 }
        def done = paid?
      end
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "define_method overwritten outside class",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == name }
        end
        def done = paid?
      end
      Order.define_method(:paid?) { 1 }
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "def overwritten after loop",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == name }
        end
        def paid? = 1
        def done = paid?
      end
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "prepended module inside class",
    <<~RUBY,
      module OverridePaid
        def paid? = 1
      end
      class Order
        prepend OverridePaid
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == name }
        end
        def done = paid?
      end
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "prepended module outside class",
    <<~RUBY,
      module OverridePaid
        def paid? = 1
      end
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == name }
        end
        def done = paid?
      end
      Order.prepend(OverridePaid)
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "array mutated during iteration",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        names = [:open]
        names.each do |name|
          names << :paid if name == :open
          define_method(:"\#{name}?") { @state == name }
        end
        def done = paid?
      end
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "string elements returned directly",
    <<~RUBY,
      class Order
        ["open", "paid"].each do |name|
          define_method(name) { name }
        end
        def done = paid
      end
    RUBY
    "Order.new.done",
    "Order#done"
  ],
  [
    "duplicate names in array",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        [:open, :paid, :paid].each do |name|
          define_method(:"\#{name}?") { name == :paid ? 1 : false }
        end
        def done = paid?
      end
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "colliding fixed method name",
    <<~RUBY,
      class Order
        [:open, :paid].each do |name|
          define_method(:paid?) { name == :paid ? 1 : false }
        end
        def done = paid?
      end
    RUBY
    "Order.new.done",
    "Order#done"
  ],
  [
    "block parameter shadowing loop parameter",
    <<~RUBY,
      class Order
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { |name| name }
        end
        def done = paid?(123)
      end
    RUBY
    "Order.new.done",
    "Order#done"
  ],
  [
    "early return with different type",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") do
            return 1 if @state == :open
            @state == name
          end
        end
        def done = paid?
      end
      [:open, :paid].each { |state| Order.new(state).done }
    RUBY
    "Order.new(:open).done",
    "Order#done"
  ],
  [
    "early return boolean branch",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") do
            return 1 if @state == :open
            @state == name
          end
        end
        def done = paid?
      end
      [:open, :paid].each { |state| Order.new(state).done }
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "each overridden on Array",
    <<~RUBY,
      class Array
        alias_method :orig_each, :each
        def each(&block)
          orig_each { |e| block.call(e == :paid ? :done : e) }
        end
      end
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == name }
        end
        def done = paid?
      end
    RUBY
    "Order.new(:paid).respond_to?(:paid?)",
    "Order#done"
  ],
  [
    "outer local captured",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        expected = 1
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == expected }
        end
        def done = paid?
      end
    RUBY
    "Order.new(1).done",
    "Order#done"
  ],
  [
    "alias_method override",
    <<~RUBY,
      class Order
        def other = 1
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == name }
        end
        alias_method :paid?, :other
        def done = paid?
      end
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ],
  [
    "block parameter accepts argument",
    <<~RUBY,
      class Order
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { |other| other == name }
        end
        def done = paid?(:paid)
      end
      Order.new.done
    RUBY
    "Order.new.done",
    "Order#done"
  ],
  [
    "computed send outside class",
    <<~RUBY,
      class Order
        def initialize(state) = @state = state
        [:open, :paid].each do |name|
          define_method(:"\#{name}?") { @state == name }
        end
        def done = paid?
      end
      def patch(m) = Order.send(m, :paid?) { 1 }
      patch(:define_method)
    RUBY
    "Order.new(:paid).done",
    "Order#done"
  ]
].freeze
