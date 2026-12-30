# frozen_string_literal: true

# template_places.rb PLAN: adds to a plan of plan.rb the values that the
# app's templates give, each with the type that `sigfactory check` reads
# there, and each template's Ruby with the places of those values, where
# template_values.rb puts a call around each while the tests run.
#
# Nothing is written for a template but the variables of its view, so a place
# here is one expression and not one declaration, a count of its own. It runs in
# the app's bundle after `sigfactory rbs`, with a scarp that knows --values.
require "json"
require_relative "marks"
require_relative "plan"
require "sigfactory/cli"

module HeldTypes
  class TemplatePlaces
    # What scarp calls each node that gives a value. Literals say their own
    # class, and so does the name of a class.
    KINDS = {
      Prism::CallNode => "call", Prism::YieldNode => "call",
      Prism::LocalVariableReadNode => "local_read", Prism::ItLocalVariableReadNode => "local_read",
      Prism::InstanceVariableReadNode => "instance_variable_read",
      Prism::ConstantReadNode => "constant", Prism::ConstantPathNode => "constant"
    }.freeze
    # The end that Templates.read puts behind each template's code.
    TAIL = "\nend; end\n"

    # unlisted: the expressions of the templates that the checker says nothing of.
    attr_reader :rows, :codes, :unlisted

    def initialize(shapes)
      @shapes = shapes
      @types = {}
      @rows = []
      @codes = {}
      @unlisted = 0
    end

    # source is the template's file, code the Ruby that its handler makes of it,
    # and text that Ruby as the checker read it. The text holds the code behind
    # a header, with locals of the same length in place of some instance variables,
    # so an offset is all it takes.
    def add(path, source, text, code, values)
      start = text.bytesize - TAIL.bytesize - code.bytesize
      # scarp may give a place twice, as in the two ways through a `case`.
      types = values.group_by { |v| [v["kind"], *v["start"].values, *v["end"].values] }
      places = Marks.nodes(Prism.parse(text).value).filter_map do |node|
        at = node.location
        next if at.start_offset < start

        last = Marks.ending(node)
        said = code.byteslice(at.start_offset - start, last.end_offset - at.start_offset)
        next unless Marks.said?(source, said)

        found = types[[KINDS.fetch(node.class), at.start_line, at.start_character_column, last.end_line, last.end_character_column]]
        next (@unlisted += 1; nil) unless found

        id = row(path, at.start_line - text.byteslice(0, start).count("\n"), said, node, found) or next
        [at.start_offset - start, at.end_offset - start, id]
      end
      raise "#{path}: the marked code is no Ruby" if errors(Marks.put(code, places)) > errors(code)

      @codes[path] = [code, places]
    end

    private

    # A template may yield, which only a def can.
    def errors(code) = Prism.parse("def x\n#{code}\nend").errors.size

    def row(path, line, said, node, found)
      printed = found.filter_map { _1["type"] }.uniq
      return if KINDS.fetch(node.class) == "constant" && printed.all? { _1.start_with?("singleton(") }

      # Of a place with two types a value may have either.
      type = printed.size > 1 ? printed.map { "(#{_1})" }.join(" | ") : printed.first
      states = found.map { _1["state"] }
      kind = type.nil? || states.include?("untyped") ? "untyped" : (states.include?("partial") ? "partial" : "typed")
      kind = "interface" if kind == "typed" && HeldTypes.interface?(type)
      id = @rows.size
      @rows << { "id" => "value #{id}", "at" => "#{path}:#{line}", "code" => said.lines.first.strip[0, 80], "node" => KINDS.fetch(node.class), "kind" => kind, "type" => type, "shape" => kind == "untyped" ? nil : shape(type) }
      id
    end

    def shape(type)
      @types[type] ||= @shapes.of(RBS::Parser.parse_type(type, require_eof: true))
    rescue RBS::ParsingError
      @types[type] = ["any"]
    end
  end

  # `sigfactory stats` prepares the project as `check` does, so the types here
  # are the ones a finding in a template stands on.
  module TemplateList
    ARGS = %w[check --format=json --values --validate=skip --severity-level=hint --with-fixes].freeze

    def stats(*, **)
      project, facts, = prepare(frozen: true) || (return 2)
      changed, = project.send(:checked_inputs)
      files = JSON.parse(project.send(:check_text, changed, ARGS)).fetch("files").to_h { [_1["path"], _1] }
      plan = JSON.parse(File.read(ENV.fetch("HELD_PLAN")))
      shapes = Shapes.new(HeldTypes.environment(Dir.pwd))
      places = TemplatePlaces.new(shapes)
      unread = facts.templates.reject do |template|
        values = files.dig("#{template.path}.rb", "values")
        places.add(template.path, File.read(template.path), project.send(:source, "#{template.path}.rb"), template.code, values) if template.code && values
      end
      plan["interfaces"].merge!(shapes.interfaces)
      plan["above"].merge!(shapes.above)
      places.rows.each { _1["shape"] &&= ["class", "::Encoding::Converter", []] } if ENV["HELD_SPOIL"]
      File.write(ENV.fetch("HELD_PLAN"), JSON.generate(plan.merge("values" => places.rows, "templates" => places.codes)))
      @out.puts "#{places.codes.size} templates, #{unread.size} not read; #{places.unlisted} expressions the checker says nothing of; #{places.rows.size} values: #{places.rows.map { _1["kind"] }.tally.sort.to_h}"
      0
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ENV["HELD_PLAN"] = File.expand_path(ARGV.fetch(0))
  Sigfactory::CLI.prepend(HeldTypes::TemplateList)
  exit Sigfactory::CLI.new.run(["stats"])
end
