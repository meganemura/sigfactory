# frozen_string_literal: true

# Puts typical_forms.rb into a copy of the shop as a GraphQL API of the form
# that graphql-ruby's generator writes, runs one query for each mutation, and
# prints the lines that `sigfactory check` adds once the arguments have types.
#
#   SIGFACTORY=<checkout> SHOP=<booted shop with graphql in its bundle> ruby typical_code.rb FOLDER
#
# FOLDER is made new. The Ruby and the bundle are the shop's (README.md).
require "fileutils"
require_relative "typical_forms"

SIGFACTORY = ENV.fetch("SIGFACTORY")
FOLDER = File.expand_path(ARGV.fetch(0))
abort "#{FOLDER} exists" if File.exist?(FOLDER)

def field(name) = name.to_s.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase

def type(name, base, body = "", under: "Types::#{base}") = ["types/#{field(name)}", "module Types\n  class #{name} < #{under}\n#{body.gsub(/^/, "    ")}\n  end\nend\n"]

FILES = [
  type("BaseArgument", nil, under: "GraphQL::Schema::Argument"),
  type("BaseField", nil, "argument_class Types::BaseArgument", under: "GraphQL::Schema::Field"),
  type("BaseEnum", nil, under: "GraphQL::Schema::Enum"),
  type("BaseInputObject", nil, "argument_class Types::BaseArgument", under: "GraphQL::Schema::InputObject"),
  type("BaseObject", nil, "field_class Types::BaseField", under: "GraphQL::Schema::Object"),
  type("Status", "BaseEnum", "value \"PENDING\", value: \"pending\"\nvalue \"PAID\", value: \"paid\"\nvalue \"SHIPPED\", value: \"shipped\""),
  type("StatusSymbol", "BaseEnum", "value \"PENDING\", value: :pending\nvalue \"PAID\", value: :paid"),
  type("SortBy", "BaseEnum", "value \"TOTAL\", value: :total\nvalue \"PLACED\", value: :placed_at"),
  type("SmallInput", "BaseInputObject", "argument :name, String\nargument :email, String, required: false"),
  type("OuterInput", "BaseInputObject", "argument :inner, Types::SmallInput"),
  type("CustomerInput", "BaseInputObject", <<~BODY),
    argument :name, String
    argument :email, String, required: false
    argument :quantity, Integer
    argument :due, GraphQL::Types::ISO8601Date
    argument :until, GraphQL::Types::ISO8601Date, required: false, as: :last_day
    argument :status, Types::Status

    def label = [name, email].compact.join(" ")
    def total = quantity * 3
    def range = due..(last_day || due)
    def paid? = status == "paid"
    def short = email && email.downcase
  BODY
  type("QueryType", "BaseObject", "field :a, String\ndef a = \"a\""),
  type("MutationType", "BaseObject", FORMS.keys.map { "field :#{field(_1)}, mutation: Mutations::#{_1}" }.join("\n")),
  ["saver", "class Saver\n  def self.call(input:) = new(input).save\n\n  def initialize(input)\n    @input = input\n  end\n\n  def save = @input.name.upcase + @input.quantity.to_s\nend\n"],
  ["mutations/base_mutation", "module Mutations\n  class BaseMutation < GraphQL::Schema::Mutation\n    argument_class Types::BaseArgument\n    field_class Types::BaseField\n    object_class Types::BaseObject\n    null true\n  end\nend\n"],
  *FORMS.map { |name, (arguments, body, _)| ["mutations/#{field(name)}", "module Mutations\n class #{name} < BaseMutation\n type String\n #{arguments}\n\n #{body}\n end\nend\n"] },
  ["shop_schema", "class ShopSchema < GraphQL::Schema\n  mutation(Types::MutationType)\n  query(Types::QueryType)\n  allow_legacy_invalid_variable_usages(false)\nend\n"]
].freeze

QUERIES = <<~RUBY
  ActiveRecord::Base.transaction do
    Order.create!(id: 1, customer: Customer.create!(name: "Zed", id: 1), total: 5)
    #{FORMS.to_h { |name, (_, _, given)| [name, given] }.inspect}.each do |name, given|
      field = name.to_s.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase.camelize(:lower)
      given = "(\#{given})" unless given.empty?
      errors = ShopSchema.execute("mutation { \#{field}\#{given} }").to_h["errors"]
      puts "\#{name}: \#{errors.inspect[0, 200]}" if errors
    rescue StandardError, NotImplementedError => e
      puts "\#{name}: \#{e.class} \#{e.message[0, 200]}"
    end
    raise ActiveRecord::Rollback
  end
RUBY

def app(name, types)
  dir = "#{FOLDER}/#{name}"
  FileUtils.mkdir_p(dir)
  FileUtils.cp_r("#{ENV.fetch("SHOP")}/.", dir)
  FileUtils.rm_rf(["#{dir}/sig/sigfactory", "#{dir}/.sigfactory"])
  FILES.each do |path, text|
    FileUtils.mkdir_p(File.dirname("#{dir}/app/graphql/#{path}"))
    File.write("#{dir}/app/graphql/#{path}.rb", "# frozen_string_literal: true\n\n#{text}")
  end
  File.write("#{dir}/config/sigfactory.rb", "Sigfactory.graphql_type_arguments = #{types}\n", mode: "a")
  dir
end

def check(dir)
  said = %w[rbs check].map { |command| IO.popen({ "RAILS_ENV" => "test" }, ["bundle", "exec", "ruby", "-I#{SIGFACTORY}/lib", "#{SIGFACTORY}/exe/sigfactory", command], chdir: dir, err: File::NULL, &:read) }
  said.last.lines.grep(/\A\S+:\d+:\d+: /)
end

plain = app("off", false)
typed = app("on", true)
File.write("#{plain}/queries.rb", QUERIES)
puts IO.popen({ "RAILS_ENV" => "test", "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil }, ["bin/rails", "runner", "queries.rb"], chdir: plain, &:read)
File.delete("#{plain}/queries.rb")
before, after = [plain, typed].map { |dir| Thread.new { check(dir) } }.map(&:value)
puts (after - before).map { "+ #{_1.chomp[0, 220]}" }, (before - after).map { "- #{_1.chomp[0, 220]}" }
puts "#{FORMS.size} mutations, #{(after - before).size} lines more"
