# frozen_string_literal: true

require "test_helper"

# The refusals of a nil that a `rescue` on the same line answers.
class RescuedCallsTest < Minitest::Test
  # The name that is refused is written as «name».
  def answered?(text, message = "Type `(::URI::HTTP | nil)` does not have method `host`")
    at = text.index("«") or raise "no place"
    plain = text.delete("«»")
    line = text[0...at].count("\n") + 1
    column = at - (text[0...at].rindex("\n") || -1) - 1
    row = Sigfactory::Diagnostic.new(path: "a.rb", line:, column:, severity: "error", id: "Ruby::NoMethod", message:, model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::RescuedCalls.new { plain }.answered?(row)
  end

  def test_a_plain_value_behind_the_line_answers_the_nil
    assert answered?("@address = lookup(link.«host») rescue nil\n")
    assert answered?("def host = (link.«host» rescue \"none\")\n")
    assert answered?("rows.each { |link| puts(link.«host») rescue nil }\n")
  end

  def test_what_the_rescue_does_not_answer_stays
    refute answered?("@address = lookup(link.«host»)\n")
    refute answered?("@address = lookup(link.host) rescue link.«host»\n")
    refute answered?("@address = lookup(link.«host») rescue link.path\n")
    refute answered?("@later = -> { link.«host» } rescue nil\n")
    refute answered?("@rows = links.lazy.map { |link| link.«host» } rescue nil\n")
    refute answered?("link.«host»\nlookup(1) rescue nil\n")
    # A misspelled call is refused for the class of the link too.
    refute answered?("@address = lookup(link.«hsot») rescue nil\n", "Type `::URI::HTTP` does not have method `hsot`")
  end

  # What a rescued line brings behind its nil says nothing of the lines beside
  # it: main left the path of the address out, and it stays left out.
  def test_a_rescued_line_keeps_no_other_refusal
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/models/desk_links.rb", <<~'RUBY')
        class DeskLinks
          def after(link)
            year = Order.find(1).coupon.expires_on.year rescue nil
            uri = URI.parse("https:" + link.to_s)
            size = uri.host.present? && uri.path.length
            [size, year]
          end

          def misspelled(link)
            note = Order.find(1).note.strip.upcsae rescue nil
            uri = URI.parse("https:" + link.to_s)
            size = uri.host.present? && uri.path.length
            [size, note]
          end

          def computed = (Order.find(1).coupon.expires_on rescue Order.find(2).coupon.expires_on)
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/models/desk_links.rb")
      assert_equal %w[10 16], out.scan(/desk_links\.rb:(\d+):/).flatten.uniq, out + err
    end
  end
end
