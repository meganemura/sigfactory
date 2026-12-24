# frozen_string_literal: true

# Asks lib/sigfactory/own_renders.rb of CHECKOUT about each form of forms.rb and runs it in a process of its own.
# HOLE: the rule leaves the call out, no other render of the texts counts, and the call reaches the controller's render.
#
#   CHECKOUT=<sigfactory> bundle exec ruby run.rb [--only WORD]
require "open3"
$LOAD_PATH.unshift("#{ENV.fetch("CHECKOUT")}/lib")
require "sigfactory/own_renders"
require "sigfactory/outside_renders"
LIBRARY = <<~RUBY
  class Module
    def delegate(*names, to:) = names.each { |n| define_method(n) { |*a| send(to).public_send(n, *a) } }
  end
  module Library
    module Pages
      def render(*) = :page
    end
    def self.dress(one) = one.extend(Pages)
    class Label
      def initialize(*) = nil
      include Pages
    end
    class Shelf
      Label = Library::Label
    end
  end
  class PagesController
    include Library::Pages
    KEPT_PAGE = new
  end
RUBY
only = ARGV[0] == "--only" ? ARGV[1] : nil
File.write("own_renders_text.rb", "class Label\n  prepend Library::Pages\nend\n")
begin
  eval(File.read("#{__dir__}/forms.rb")).each do |name, label, more, expression, call = expression| # rubocop:disable Security/Eval
    next if only && !name.match?(only)

    real, = Open3.capture2e(RbConfig.ruby, "-W0", "-e", "#{LIBRARY}\n#{label}\n#{more}\nputs((#{expression}).inspect)")
    node = Prism.parse(call).value.statements.body.first
    texts = { "app/label.rb" => label, "lib/more.rb" => more, "app/call.rb" => call }
    rule = Sigfactory::OwnRenders.new(texts)
    own = rule.own?(node)
    # Another render that still counts for every page keeps the variables untyped by itself.
    other = texts.any? { |_, text| Sigfactory::OutsideRenders.scan(text).any? { !rule.own?(_1.call) } }
    real = real.lines.last.to_s.strip[0, 60]
    puts "#{(own && !other && real != ":label" ? "HOLE" : "ok").ljust(5)}#{name.ljust(58)} left out: #{own.to_s.ljust(5)} runs #{real}"
  end
ensure
  File.delete("own_renders_text.rb")
end
