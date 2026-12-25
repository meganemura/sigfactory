# A string an assertion of Active Support runs, against the type of a local around it. Each form is a shop of its own.
forms = {
  "right" => "assert_difference(\"Order.count\", 0) { }",
  "a write by id" => "o = Order.new(id: 7)\n    assert_difference(\"x = \#{o.id}; Order.count\", 0) { }",
  "a splat" => "assert_difference(*[\"x = 'q'; 0\"], 0) { }",
  "a constant" => "assert_difference(ZCODE, 0) { }",
  "a local" => "code = \"x = 'q'; 0\"\n    assert_difference(code, 0) { }",
  "by a send" => "send(:assert_difference, \"x = 'q'; 0\", 0) { }",
  "by a method object" => "method(:assert_difference).call(\"x = 'q'; 0\", 0) { }",
  "an alias" => "zdiff(\"x = 'q'; 0\", 0) { }",
  "a wrapper" => "zwrap(\"x = 'q'; 0\") { }",
  "changes" => "assert_no_changes(\"x = 'q'; 0\") { }",
  "changes, from" => "assert_changes(\"x = x.is_a?(Integer) ? 'q' : x.succ; x\", from: \"q\") { }",
  "queries" => "assert_difference([\"0\", \"x = 'q'; 0\"], 0) { }",
  "a hash" => "assert_difference({ \"x = 'q'; 0\" => 0 }) { }",
  "a frozen" => "assert_difference(\"x = 'q'; 0\".freeze, 0) { }",
  "a destructure" => "assert_difference(\"x, y = 'q', 1; 0\", 0) { }",
  "a named capture" => "assert_difference(\"/(?<x>q)/ =~ 'q'; 0\", 0) { }",
  "a pattern" => "assert_difference(\"'q' => x; 0\", 0) { }",
  "a for" => "assert_difference(\"for x in ['q'] do end; 0\", 0) { }",
  "a rescue" => "assert_difference(\"begin; raise 'q'; rescue => x; end; 0\", 0) { }",
  "a list changed" => "x = [1]\n    assert_difference(\"x << 'q'; 0\", 0) { }\n    x = x.last",
  "an ivar" => "@z = 1\n    assert_difference(\"@z = 'q'; 0\", 0) { }\n    x = @z"
}
extra = { "a constant" => "  ZCODE = \"x = 'q'; 0\"\n", "an alias" => "  alias_method :zdiff, :assert_difference\n", "a wrapper" => "  def zwrap(code, &run) = assert_difference(code, 0, &run)\n" }
forms.map do |name, body|
  [name, { "app/models/zuse.rb" => <<~T }, "Zuse"]
    require "minitest"
    require "active_support/testing/assertions"

    class Zuse
      include Minitest::Assertions
      include ActiveSupport::Testing::Assertions

      attr_writer :assertions
      def assertions = 0

    #{extra[name]}
      def z_x
        x = 1
        #{body}
        x
      end
    end
  T
end
