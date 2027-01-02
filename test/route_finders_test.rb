# frozen_string_literal: true

require "test_helper"
require "sigfactory/names/route_finders"

class RouteFindersTest < Minitest::Test
  LIB1 = <<~RUBY
    class Row
      def self.rows = @rows ||= []
      def self.make = new.tap { |row| rows << row }
      def self.get(*numbers)
        return rows.values_at(*numbers.flatten.map(&:to_i)) if numbers.size > 1 || numbers.first.is_a?(Array)
        rows.fetch(numbers.first.to_i)
      end
    end
    class Desk
      def self.path(text) = @path = text
      def self.visit(text, **query)
        found = @path.split("/").zip(text.split("/")).select { |part, _| part.start_with?(":") }
        new(query.merge(found.to_h { |part, value| [part.delete_prefix(":").to_sym, value] })).show
      end
      attr_reader :params
      def initialize(params) = @params = params
    end
  RUBY

  LIB2 = <<~RUBY
    class Row
      class << self
        def rows = @rows ||= []
        def make = rows.push(new).last
        def get(number, *others)
          many = number.is_a?(Array) || others.any?
          many ? [number, *others].flatten.map { |one| row(one) } : row(number)
        end
        private
        def row(number) = rows.fetch(Integer(number))
      end
    end
    class Desk
      class << self
        attr_accessor :pattern
        def path(text)
          names = text.scan(/:\\w+/)
          self.pattern = /\\A\#{names.reduce(text) { |line, name| line.sub(name, "(?<\#{name[1..]}>[^/]+)") }}\\z/
        end
        def visit(text, **query)
          params = query.dup
          pattern.match(text).named_captures.each { |name, value| params[name.to_sym] = value }
          new(params).show
        end
      end
      def initialize(params) = @params = params
      def params = @params
    end
  RUBY

  def test_extracts_routes_and_resolves_required_segment
    [LIB1, LIB2].each do |lib|
      routes = Sigfactory::RouteFinders.routes("library.rb" => lib)
      assert_equal 1, routes.size

      app = "class Egg < Row; end\nclass EggDesk < Desk\n  path \"/eggs/:id\"\n  def show = Egg.get(params[:id])\nend\n"
      res = Sigfactory::RouteFinders.resolved({ "lib/a.rb" => app }, routes)
      assert_equal 1, res.size
      assert_equal "::Egg", res.first.result_type

      no_seg = "class Egg < Row; end\nclass EggDesk < Desk\n  path \"/eggs\"\n  def show = Egg.get(params[:id])\nend\n"
      assert_equal [], Sigfactory::RouteFinders.resolved({ "lib/a.rb" => no_seg }, routes)

      fallback = "class Egg < Row; end\nclass EggDesk < Desk\n  path \"/eggs/:id\"\n  def show = Egg.get(params[:ids] || params[:id])\nend\n"
      assert_equal [], Sigfactory::RouteFinders.resolved({ "lib/a.rb" => fallback }, routes)

      direct_new = app + "\nEggDesk.new(id: ['0']).show\n"
      assert_equal [], Sigfactory::RouteFinders.resolved({ "lib/a.rb" => direct_new }, routes)

      regex_alt = "class Egg < Row; end\nclass EggDesk < Desk\n  path \"/eggs|other/:id\"\n  def show = Egg.get(params[:id])\nend\n"
      assert_equal [], Sigfactory::RouteFinders.resolved({ "lib/a.rb" => regex_alt }, routes)

      wrong_action = "class Egg < Row; end\nclass EggDesk < Desk\n  path \"/eggs/:id\"\n  def helper = Egg.get(params[:id])\nend\n"
      assert_equal [], Sigfactory::RouteFinders.resolved({ "lib/a.rb" => wrong_action }, routes)

      sub_desk = app + "\nclass SubDesk < EggDesk\n  path \"/other\"\nend\n"
      assert_equal [], Sigfactory::RouteFinders.resolved({ "lib/a.rb" => sub_desk }, routes)
    end

    reversed = LIB1.sub("query.merge(found.to_h", "found.to_h")
    assert_equal [], Sigfactory::RouteFinders.routes("library.rb" => reversed)

    reopen_lib = LIB1 + "\nclass Row\n  def self.get(*) = []\nend\n"
    assert_equal [], Sigfactory::RouteFinders.routes("library.rb" => reopen_lib)
  end
end
