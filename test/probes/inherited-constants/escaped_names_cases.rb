# frozen_string_literal: true

# A single literal names the method. Only the spelling of that literal varies.
names = ['\x63onst_missing', 'const_\x6dissing', 'const_missin\147', 'const_\u006dissing', 'const_missin\u{67}']
forms = ['"%s"', ':"%s"', '%%Q{%s}', '%%Q(%s)']
rows = names.product(forms).map do |name, form|
  literal = form % name
  source = <<~CODE
    module Writer
      def fill
        @x = 's'
        nil
      end
    end
    class A; end
    A.define_singleton_method(#{literal}) { |_| Writer }
    class Q
      include A::Missing
      def set
        @x = 1
        nil
      end
      def got = @x
    end
  CODE
  [literal, source, "q = Q.new; q.set; q.fill; q.got", "Q#got"]
end
CASES = (rows + [
  ["other name", 'class A; end; A.define_singleton_method("const_\x6diss") { |_| 1 }; class Q; def got = 1; end', "Q.new.got", "Q#got"],
  ["known mixin", "class Q; include Comparable; def got = 2; end", "Q.new.got", "Q#got"]
]).freeze
