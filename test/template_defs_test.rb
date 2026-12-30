# frozen_string_literal: true

require_relative "test_helper"

# The methods that a template defines for its own lines (TemplateDefs).
class TemplateDefsTest < Minitest::Test
  VIEW = "::Sigfactory::AnyView"

  # Whether each call of the name, by its line, loses its refusal.
  def gone(name, code)
    read = Sigfactory::TemplateDefs.new("class #{VIEW}; def template(); #{code}\nend; end\n")
    lines = code.lines.each_index.map { _1 + 1 }
    lines.select do |line|
      read.answers?(Sigfactory::Diagnostic.new(path: "app/views/a.html.erb", line:, column: 0, severity: "error", id: "Ruby::NoMethod", message: "Type `#{VIEW}` does not have method `#{name}`",
                                               model: nil, kind: nil, name: nil, nil_read: false, suggestion: nil))
    end
  end

  def test_a_call_below_the_def_goes
    assert_equal [2, 3], gone("tall", "def tall = 4\ntall\n[1].each { tall }\nshort\n")
    assert_equal [3], gone("tall", "tall\ndef tall = 4\ntall\n")
    assert_equal [2], gone("tall", "def tall = 4\nself.tall; tall\norder.tall\n")
  end

  def test_a_def_that_may_not_have_run_keeps_the_refusal
    assert_empty gone("tall", "if note\ndef tall = 4\nend\ntall\n")
    assert_empty gone("tall", "[].each do\ndef tall = 4\nend\ntall\n")
    assert_empty gone("tall", "def self.tall = 4\ntall\n")
    assert_empty gone("tall", "def wide\ndef tall = 4\nend\ntall\n")
    assert_empty gone("tall", "class Row\ndef tall = 4\nend\ntall\n")
    assert_empty gone("tall", "def tall = 4\nundef tall\ntall\n")
    assert_empty gone("tall", "def tall = 4\nself.class.send(:remove_method, \"tall\")\ntall\n")
  end

  # Two calls on a line, one of them right: the refusal does not say which.
  def test_a_line_with_a_wrong_call_keeps_the_refusal
    assert_empty gone("tall", "def tall = 4\ntall; tall(1)\n")
    assert_empty gone("tall", "tall; def tall = 4; tall\n")
  end

  def test_the_arguments_have_to_fit
    code = "def tall(one, two = 1, *, wide:, deep: 2) = one\n"
    right = ["tall(1, wide: 1)", "tall(1, 2, 3, wide: 1, deep: 3)"]
    wrong = ["tall(1)", "tall(wide: 1)", "tall(1, wide: 1, high: 2)", "tall(*rows, wide: 1)", "tall(1, **options)", "tall"]
    right.each { assert_equal [2], gone("tall", "#{code}#{_1}\n"), _1 }
    wrong.each { assert_empty gone("tall", "#{code}#{_1}\n"), _1 }
    assert_empty gone("tall", "def tall = 4\ntall(1)\n")
    assert_empty gone("tall", "def tall(one) = one\ntall\n")
    assert_empty gone("tall", "def tall = 4\ntall\ndef tall(one) = one\ntall(1)\n")
  end

  # A def calls another one once it is called itself, so the order of the two
  # says nothing: both have to stand ahead of the first call.
  def test_a_def_that_calls_another
    assert_equal [1], gone("tall", "def area = tall * 2\ndef tall = 4\narea\n")
    assert_equal [2], gone("tall", "def tall = 4\ndef area = tall * 2\narea\n")
    assert_empty gone("tall", "def area = tall * 2\narea\ndef tall = 4\n")
    assert_empty gone("tall", "def area = tall * 2\n[1].map(&:area)\ndef tall = 4\n")
    assert_empty gone("tall", "def area = tall * 2\nsend(\"area\")\ndef tall = 4\n")
  end

  # What Ruby itself does with each program, on a class whose method is the
  # template: a call that loses its refusal never raises for its name or its
  # arguments.
  def test_a_call_that_goes_runs
    parts = ["def tall = 4", "def tall(one) = one", "def area = tall", "def area = tall(1)", "tall", "tall(1)", "area", "[1].each { tall }", "if false then def tall = 4 end"]
    parts.repeated_permutation(3).each do |lines|
      cleared = gone("tall", "#{lines.join("\n")}\n")
      next if cleared.empty?

      view = Class.new
      view.class_eval("def template(); #{lines.join("\n")}\nend", "page", 1) # rubocop:disable Style/EvalWithLocation
      begin
        view.new.template
      rescue NameError, ArgumentError => e
        line = e.backtrace_locations.to_a.select { _1.path == "page" }[e.is_a?(ArgumentError) ? 1 : 0]&.lineno
        refute_includes cleared, line, "#{lines.inspect}: #{e.message}"
      end
    end
  end

  PAGE = <<~ERB
    <%
      def tall = 4

      def area(wide)
        wide * tall
      end
    %>
    <p><%= tall %></p>
    <% [1, 2].each do |wide| %>
      <%= area(wide) %>
      <%= area %>
      <%= aera(wide) %>
    <% end %>
    <%= tall(1) %>
  ERB

  def test_a_page_of_the_shop
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      page = File.join(dir, "app/views/receipt_mailer/receipt.html.erb")
      FileUtils.mkdir_p(File.dirname(page))
      File.write(page, PAGE)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.check_templates = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["11 `area`", "12 `aera`", "14 `tall`"], out.scan(/receipt\.html\.erb:(\d+):.*does not have method (`\w+`)/).map { _1.join(" ") }, out + err
    end
  end
end
