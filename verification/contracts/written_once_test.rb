# frozen_string_literal: true

# RBS takes one declaration of a method, and a class only where each name
# around it is declared too. So two contracts that both write one method, or
# one that writes `module ::Rack::Request::Helpers` alone, stop the pipeline
# of every application where they stand. A pull request does not run that
# pipeline on the target applications, so this test reads what each contract
# may write from its own file: the RBS in its strings, and the methods of
# `gives` where `write` hands them on.
#
# Boundary: a method whose class the text does not spell, as `::#{name}`, is
# not read, and a class that a contract makes up for its probe counts as any
# other.

require "minitest/autorun"
require "prism"
require_relative "contracts"

class WrittenOnceTest < Minitest::Test
  # Each with why the two never meet in one file.
  APART = {
    "Object#presence" => "kept_values leaves it out where strong_parameters wrote",
    "Desk#helpers" => "a class of the probes",
    "ActionDispatch::Routing::_PathParameter#to_param" => "application_surface writes it where routes did not"
  }.freeze

  # The names of the frameworks and of the parser library, which the
  # pipeline declares by itself where the application holds them.
  FRAMEWORKS = %w[ActionController ActionDispatch ActionMailbox ActionMailer ActionView ActionView::Helpers ActiveModel ActiveRecord ActiveSupport Minitest Parslet].freeze

  OWNER = /^(\s*)(?:class|module|interface) ((?:::)?[A-Z_][\w:]*)/
  OPENED = /^\s*(?:class|module|interface) /
  NAMED = /^\s*(?:class|module|interface) (?:::)?([A-Z_][\w:]*)/
  METHOD = /^(\s*)def ((?:self\.)?[\w!?=\[\]+<>-]+):/
  WRITE = /def self\.write\(page\).*?\n    end/m

  # The text of each string of the file, with nothing where a value goes in.
  def strings(source)
    found = []
    queue = [Prism.parse(source).value]
    while (node = queue.shift)
      case node
      when Prism::StringNode then found << node.unescaped
      when Prism::InterpolatedStringNode then found << node.parts.map { _1.is_a?(Prism::StringNode) ? _1.unescaped : "\#{}" }.join
      end
      queue.concat(node.compact_child_nodes)
    end
    found
  end

  def declared(text)
    owners = [] # Each class or module that is open here, with its column.
    text.each_line.filter_map do |line|
      if (indent, name = line.match(OWNER)&.captures)
        owners = owners.take_while { |column, _| column < indent.size }
        outer = name.start_with?("::") || owners.empty? ? nil : owners.last.last
        owners << [indent.size, [outer, name.delete_prefix("::")].compact.join("::")]
        nil
      elsif line.match?(OPENED) then owners.clear && nil
      elsif (indent, name = line.match(METHOD)&.captures)
        owners = owners.take_while { |column, _| column < indent.size }
        "#{owners.last.last}##{name}" if owners.any?
      end
    end
  end

  def written(source, gives) = (strings(source).flat_map { declared(_1) } + (source[WRITE].to_s.match?(/\bgives\b/) ? gives : [])).uniq

  # The names around each class or module that the file may write and that it
  # does not declare itself. A value in the name of a class, as in
  # `module ::#{OWNER}`, is taken as the owners of what the contract gives.
  def undeclared(source, gives)
    return [] unless source.include?("page.add")

    own = strings(source).flat_map { _1.scan(NAMED).flatten }
    filled = source[WRITE].to_s.match?(/\bgives\b|(?:class|module) ::\#{/) ? gives.map { _1.split("#").first.delete_suffix("::<<self") } : []
    around = (own + filled).flat_map { |name| parts = name.split("::"); (1...parts.size).map { parts.take(_1).join("::") } }
    around.uniq - own - FRAMEWORKS
  end

  def test_no_two_contracts_write_one_method
    found = Contracts.all.each_with_object({}) do |folder, all|
      written(File.read(folder.source), folder.implementation.gives.map { _1.fetch(:method) }).each { (all[_1] ||= []) << folder.name }
    end
    assert_operator found.size, :>, 100
    twice = found.select { |_, names| names.size > 1 }
    assert_equal({}, twice.except(*APART.keys), "each of these methods is written by two contracts, and RBS refuses the second where both stand: let the one that runs later leave out what `page.written` declares, and say so in APART")
    assert_empty APART.keys - twice.keys, "these are written once now: take them out of APART"
  end

  def test_each_contract_declares_the_names_around_what_it_writes
    found = Contracts.all.to_h { |folder| [folder.name, undeclared(File.read(folder.source), folder.implementation.gives.map { _1.fetch(:method) })] }
    assert_equal({}, found.reject { |_, names| names.empty? }, "nothing may declare these names where the contract stands: write them ahead of the class in it")
  end

  def test_a_name_around_a_class_counts_where_a_value_fills_it
    source = "    def self.write(page)\n      page.add(\"module ::\#{OWNER}\\nend\\n\")\n    end\n"
    assert_equal %w[Rack Rack::Request], undeclared(source, ["Rack::Request::Helpers#get?"])
    assert_equal %w[Rack], undeclared(source.sub("\"module", "\"class ::Rack::Request\\nend\\nmodule"), ["Rack::Request::Helpers#get?"])
    assert_empty undeclared(source, ["ActionView::Helpers::TagHelper#tag"])
  end

  def test_the_reader_finds_a_method_in_a_heredoc_and_in_gives
    source = <<~'RUBY'.gsub(/^/, "    ")
      def self.write(page)
        page.add(<<~RBS)
          class ::Parcel
            def label: () -> #{TYPE}
            class Tag
              def text: () -> ::String
            end
            def self.of: () -> self
          end
        RBS
        gives
      end
    RUBY
    assert_equal ["Parcel#label", "Parcel::Tag#text", "Parcel#self.of", "Parcel#weight"], written(source, ["Parcel#weight"])
  end
end
