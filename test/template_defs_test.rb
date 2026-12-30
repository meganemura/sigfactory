# frozen_string_literal: true

require_relative "test_helper"

# The methods that a template defines for its own lines (TemplateDefs).
class TemplateDefsTest < Minitest::Test
  VIEW = "::Sigfactory::AnyView"

  # Whether each call of the name, by its line, loses its refusal.
  def gone(name, code, *others, moved: [])
    read = Sigfactory::TemplateDefs.new("class #{VIEW}; def template(); #{code}\nend; end\n", elsewhere: others.method(:include?).to_proc, moved: moved.method(:include?).to_proc)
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
    assert_empty gone("tall", "def tall = 4\nself.class.undef_method(%w[ta ll].join)\ntall\n")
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

  # A partial of the page may call a def of it, and a line may in a form that
  # is no plain call.
  def test_a_def_that_code_in_between_may_call
    assert_empty gone("tall", "def area = tall\nrender \"row\"\ndef tall = 4\n")
    assert_empty gone("tall", "def area = tall\nself.area ||= 1\ndef tall = 4\n")
    assert_equal [2], gone("tall", "size = local_assigns[:size]; if false; @output_buffer.safe_append='x'.freeze; end\ndef area = tall\n@output_buffer.safe_append='y'.freeze\ndef tall = 4\nrender \"row\"\n")
  end

  # Another template may put a def of its own in place, and a helper answers
  # ahead of this one.
  def test_a_name_that_another_text_holds
    code = "def tall(one) = one\nrender \"row\"\ntall(1)\n"
    assert_equal [3], gone("tall", code, "wide")
    assert_empty gone("tall", code, "tall")
  end

  # A block may run on another object, which has no such method.
  def test_a_call_in_a_block
    assert_equal [2, 3], gone("tall", "def tall = 4\nrows.each { |row| tall }\nlink_to(\"/\") { tall }\n")
    ["rows.instance_eval { tall }", "with_options(class: 1) { tall }", "row.link_to { tall }", "-> { tall }", "rows.each { row.instance_exec { tall } }"].each do |line|
      assert_empty gone("tall", "def tall = 4\n#{line}\n"), line
    end
    assert_empty gone("tall", "def tall = 4\nrows.each { |row| tall }\n", moved: ["each"])
    assert_equal [2], gone("tall", "def tall = 4\nrows.instance_eval(tall) { size }\n")
  end

  # What Ruby itself does with each program, on a class whose method is the
  # template: a call that loses its refusal never raises for its name or its
  # arguments.
  def test_a_call_that_goes_runs
    parts = ["def tall = 4", "def tall(one) = one", "def area = tall", "def area = tall(1)", "tall", "tall(1)", "area", "[1].each { tall }", "3.instance_eval { tall }", "self.area ||= 1", "if false then def tall = 4 end"]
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

      def stripe_width(wide)
        wide * tall
      end
    %>
    <p><%= tall %></p>
    <% [1, 2].each do |wide| %>
      <%= stripe_width(wide) %>
      <%= stripe_width %>
      <%= stirpe_width(wide) %>
    <% end %>
    <%= tall(1) %>
    <%
      def deep = 4
      def high = 4
    %>
    <%= deep %>
    <%= high %>
  ERB

  def test_a_page_of_the_shop
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      page = File.join(dir, "app/views/receipt_mailer/receipt.html.erb")
      FileUtils.mkdir_p(File.dirname(page))
      File.write(page, PAGE)
      # No check reads the partial, since no render names it.
      File.write(File.join(dir, "app/views/receipt_mailer/_other.html.erb"), "<% def deep(one) = one %>\n")
      File.write(File.join(dir, "app/helpers/high_helper.rb"), "module HighHelper\n  def high(one) = one\nend\n")
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.check_templates = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["11 `stripe_width`", "12 `stirpe_width`", "14 `tall`", "19 `deep`", "20 `high`"], out.scan(/receipt\.html\.erb:(\d+):.*does not have method (`\w+`)/).map { _1.join(" ") }, out + err
    end
  end
end
