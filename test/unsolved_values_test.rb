# frozen_string_literal: true

require "test_helper"
require "sigfactory/refusals/unsolved_values"

# A call on a value whose type the checker never found.
class UnsolvedValuesTest < Minitest::Test
  def unsolved?(type, *signatures)
    row = Sigfactory::Diagnostic.new(path: "a.rb", line: 1, column: 0, severity: "error", id: "Ruby::NoMethod", message: "Type `#{type}` does not have method `gsub`",
                                     model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::UnsolvedValues.unsolved?(row) { signatures }
  end

  def test_only_a_type_parameter_that_no_signature_of_the_app_names
    assert unsolved?("A(59)")
    assert unsolved?("Elem(3)", "class Cart\n  A: ::A::B\nend\n")
    assert unsolved?("A(59)", "class Cart\n  def a: () -> ::A\n  include A::B\nend\n")
    refute unsolved?("A(59)", "class Cart\n  def twice: [A] (A) -> A\nend\n")
    ["::A", "::String", "(A(59) | nil)", "::Array[A(59)]", "bot"].each { refute unsolved?(_1), _1 }
  end

  def test_the_check_keeps_a_misspelled_name_on_a_value_with_a_class
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/services/styles.rb"), <<~RUBY)
        class Styles
          MARKS = { "*" => "strong" }.freeze
          def unknown(line)
            line = MARKS.reduce(line) { |styled, (mark, tag)| styled.gsub(mark, tag) }
            line
          end
          def known
            line = MARKS.reduce("a") { |styled, (mark, tag)| styled.gsbu(mark, tag) }
            line
          end
        end
      RUBY
      _, out, = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/styles.rb")
      assert_equal ["app/services/styles.rb:8"], out.lines.grep(/styles/).map { _1[/\A[^:]+:\d+/] }.uniq, out
    end
  end
end
