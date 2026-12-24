# frozen_string_literal: true

# A variable that a module writes, where code mixes the module in under a name
# that its text does not give, as `[Crate, Letter].each { _1.include Signed }`
# does. What another class writes in the variable may be on the same object.
SIGNED = "module Signed\n  def sign\n    @mark = \"x\"\n  end\n\n  def mark = @mark\nend\n"

CASES = [
  ["a list of classes that write nothing (right)", <<~RUBY, "Parcel.new.tap(&:sign).mark", "Signed#mark"],
    #{SIGNED}
    class Parcel
      include Signed
    end
    class Crate
    end
    [Crate].each { |one| one.include Signed }
  RUBY
  ["a class of the list writes it too", <<~RUBY, "Crate.new.tap(&:stamp).mark", "Signed#mark"],
    #{SIGNED}
    class Parcel
      include Signed
    end
    class Crate
      def stamp = @mark = 1
    end
    [Crate].each { |one| one.include Signed }
  RUBY
  ["a class above one of the list writes it", <<~RUBY, "Crate.new.tap(&:stamp).mark", "Signed#mark"],
    #{SIGNED}
    class Parcel
      include Signed
    end
    class Box
      def stamp = @mark = 1
    end
    class Crate < Box
    end
    [Crate].each { |one| one.include Signed }
  RUBY
  ["a class below one of the list writes it", <<~RUBY, "Crate.new.tap(&:stamp).mark", "Signed#mark"],
    #{SIGNED}
    class Parcel
      include Signed
    end
    class Box
    end
    class Crate < Box
      def stamp = @mark = 1
    end
    [Box].each { |one| one.include Signed }
  RUBY
  ["another module of the list's class writes it", <<~RUBY, "Crate.new.tap(&:stamp).mark", "Signed#mark"],
    #{SIGNED}
    module Stamped
      def stamp = @mark = 1
    end
    class Parcel
      include Signed
    end
    class Crate
      include Stamped
    end
    [Crate].each { |one| one.include Signed }
  RUBY
  ["a writer that attr_writer makes", <<~RUBY, "Crate.new.tap { _1.mark = 1 }.mark", "Signed#mark"],
    #{SIGNED}
    class Parcel
      include Signed
    end
    class Crate
      attr_writer :mark
    end
    [Crate].each { |one| one.include Signed }
  RUBY
  ["a module that mixes it in is mixed in late", <<~RUBY, "Crate.new.tap(&:stamp).mark", "Signed#mark"],
    #{SIGNED}
    module Held
      include Signed
    end
    class Parcel
      include Signed
    end
    class Crate
      def stamp = @mark = 1
    end
    [Crate].each { |one| one.include Held }
  RUBY
  ["an object that is extended", <<~RUBY, "Crate.new.tap(&:stamp).then { Desk.hold(_1, Signed) }.mark", "Signed#mark"],
    #{SIGNED}
    class Parcel
      include Signed
    end
    class Crate
      def stamp = @mark = 1
    end
    class Desk
      def self.hold(one, by) = one.extend(by)
    end
  RUBY
  ["a write by a name on a class of the list", <<~RUBY, "Crate.new.tap(&:stamp).mark", "Signed#mark"],
    #{SIGNED}
    class Parcel
      include Signed
    end
    class Crate
      def stamp = instance_variable_set(:@mark, 1)
    end
    [Crate].each { |one| one.include Signed }
  RUBY
  ["a def gives the module with the send to another class", <<~RUBY, "Crate.tap { |crate| Use.new.go(crate) }.new.tap { |crate| crate.go(:fill) }.title", "Crate#title"],
    module Kit
      def go(name) = send(name, 1)
    end
    class Crate
      attr_reader :title

      def initialize = fill("a")

      private

      def fill(item) = @title = item
    end
    class Other
      include Kit
    end
    class Use
      def go(on) = on.include(Kit)
    end
  RUBY
  ["no code gives the module with the send to the class", <<~RUBY, "Crate.new.title", "Crate#title"]
    module Kit
      def go(name) = send(name, 1)
    end
    class Crate
      attr_reader :title

      def initialize = fill("a")

      private

      def fill(item) = @title = item
    end
    class Other
      include Kit
    end
  RUBY
].freeze
