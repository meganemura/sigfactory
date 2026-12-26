# frozen_string_literal: true

# A method hands back an anonymous module. A value mixin can place its
# definition ahead of an inherited method on either side of the class.
rows = %w[include prepend extend].product(%w[Module ::Module], %w[title size], %w[def define_method]).map do |mixer, mod, name, form|
  body = form == "def" ? "def #{name} = 'late'" : "define_method(:#{name}) { 'late' }"
  class_side = mixer == "extend"
  source = <<~CODE
    class Base
      def #{"self." if class_side}#{name} = 1
    end
    module Kit
      def self.has = #{mod}.new { #{body} }
    end
    class Small < Base
      #{mixer} Kit.has
    end
    class Use
      def go = Small#{".new" unless class_side}.#{name}
    end
  CODE
  [[mixer, mod, name, form].join(" "), source, "Use.new.go", "Use#go"]
end
CASES = (rows + [
  ["known parent", "class Base; def title = 1; end; class Small < Base; end; class Use; def go = Small.new.title; end", "Use.new.go", "Use#go"],
  ["ordinary class method", "class Small; def self.size = 2; end; class Use; def go = Small.size; end", "Use.new.go", "Use#go"]
]).freeze
