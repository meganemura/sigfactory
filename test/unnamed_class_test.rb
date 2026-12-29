# frozen_string_literal: true

require "test_helper"

# UnnamedClass: calls in the block of a class that has no name, and on a value
# with a method of its own. Each line that ends in `# raises` fails when it
# runs, and stays refused.
class UnnamedClassTest < Minitest::Test
  TEXT = <<~RUBY
    class Unnamed
      def entry
        Struct.new(:terms) do
          def size = terms.size
          def other = size
          def list = to_a
          def wrong = termz # raises
        end.new([1])
      end

      def order
        Class.new(Order) do
          has_many :things
          hsa_many :things # raises
          def heading = total.to_s
          def self.newest = order(:id).last
          def long
            note
            noot # raises
          end
        end.new
      end

      def plain
        Class.new do
          attr_reader :me
          define_method(:three) { 3 }
          def one = two + three
          def two = 2
          def four = me
          def wrong = tww # raises
        end
      end

      def below(parent)
        Class.new(parent) do
          def one = given_by_the_parent
        end
      end

      def mixed
        Module.new do
          def one = two
          def two = 2
          def wrong = tww # raises
        end
      end

      def value
        object = Object.new
        def object.title = "x"
        def object.long
          title
          titel # raises
        end
        object.define_singleton_method(:price) { 1 }
        other = Object.new
        other.title # raises
        [object.title, object.price]
        object.pirce # raises
      end
    end
  RUBY

  # Rails makes a module of the block for the views of the controller.
  VIEWS = <<~RUBY
    module NotesLinks
      extend ActiveSupport::Concern
      included do
        helper do
          def page_link = link_to("notes", "/")
          def wrong_page = link_two("notes", "/") # raises
        end
      end
    end
    module InstalledLinks
      def self.included(base)
        base.class_eval do
          helper do
            def installed_link = link_to("notes", "/")
            def broken_link = link_two("notes", "/") # raises
          end
        end
      end
    end
    class NotesController < ApplicationController
      include NotesLinks
      include InstalledLinks
      helper do
        def heading(text) = tag.h1(strong(text))
        def strong(text) = link_to(text, "/")
        def shown = signed
        def wrong = sigend # raises
      end
      helper_method :signed

      def index = render(inline: "a")
      def wrong = heading("a") # raises

      private

      def signed = "me"
    end
    module Shelf
      class ::NotesController
        helper do
          def shelf_link = link_to("shelf", "/")
        end
      end
    end
  RUBY

  def test_a_def_in_a_helper_block_answers_what_a_view_does
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FileUtils.mkdir_p(File.join(dir, "app/controllers"))
      File.write(File.join(dir, "app/controllers/application_controller.rb"), "class ApplicationController < ActionController::Base\nend\n")
      File.write(File.join(dir, "app/controllers/notes_controller.rb"), VIEWS)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/controllers/notes_controller.rb")
      raising = VIEWS.lines.each_with_index.filter_map { |line, index| index + 1 if line.include?("# raises") }
      assert_equal raising, out.lines.filter_map { Integer($1) if _1 =~ /notes_controller\.rb:(\d+):/ }.uniq, out + err
    end
  end

  def test_what_the_class_or_the_value_answers_is_not_refused
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "app/services/unnamed.rb"), TEXT)
      order = File.join(dir, "app/models/order.rb")
      File.write(order, File.read(order).sub(/^    def newest_first.*\n/) { "#{_1}    def oldest = newest_first.last\n    def wrong = ordr(:id)\n" })
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", "app/services/unnamed.rb", "app/models/order.rb")
      raising = TEXT.lines.each_with_index.filter_map { |line, index| index + 1 if line.include?("# raises") }
      assert_equal raising, out.lines.filter_map { Integer($1) if _1 =~ /unnamed\.rb:(\d+):/ }.uniq, out + err
      assert_equal %w[ordr], out.lines.filter_map { _1[/order\.rb:.*does not have method `(\w+)`/, 1] }, out + err
      refute_includes out, "not declared"
    end
  end
end
