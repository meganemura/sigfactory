# frozen_string_literal: true

require "rbs"
require "json"

module Chain
  # A tracer in the checker's transient input, never a suggested signature.
  class MarkerWriter
    def self.locations(text)
      locations = {}
      RBS::Parser.parse_signature(text).last.each do |decl|
        next unless RBS::AST::Declarations::Class === decl || RBS::AST::Declarations::Module === decl
        owner = decl.name.to_s
        next unless owner.start_with?("::")
        decl.members.each do |member|
          next unless RBS::AST::Members::MethodDefinition === member
          next unless member.overloads.one? && !member.overloading?
          name = member.name
          fun = member.overloads.first.method_type.type
          key = "l:#{owner}#{member.singleton? ? "." : "#"}#{name}"
          locations[key] = fun.return_type.location if fun.return_type.to_s == "untyped"
          next if member.singleton?
          args = fun.required_positionals + fun.optional_positionals + fun.trailing_positionals
          args.each do |p|
            next unless p.name && p.type.to_s == "untyped"
            locations["p:#{owner}##{name}(#{p.name})"] = p.type.location
          end
          fun.required_keywords.merge(fun.optional_keywords).each do |kw,p|
            locations["p:#{owner}##{name}(#{kw})"] = p.type.location if p.type.to_s == "untyped"
          end
        end
      end
      locations
    end

    attr_reader :rounds

    def initialize(plan)
      @plan = plan
      @rounds = []
      @cache = {}
      names = plan.values.flat_map(&:values)
      raise "marker collision" unless names.uniq.size == names.size && names.all? { |s| /\A::KeystoneTrace[0-9]+\z/.match?(s) }
    end

    def overlay(files)
      marked = []
      output = files.dup
      @plan.each do |path,labels|
        text = files[path]
        next unless text
        cached = @cache[path]
        unless cached && cached.first == text
          locations = self.class.locations(text)
          edits = labels.filter_map { |id,name| [locations[id],name] if locations[id] }
          copy = text.dup
          edits.sort_by { |loc,_| -loc.start_pos }.each do |loc,name|
            raise "position drift" unless copy[loc.start_pos...loc.end_pos] == "untyped"
            copy[loc.start_pos...loc.end_pos] = name
          end
          edits.each { |_,name| copy << "\nclass #{name}\nend\n" }
          RBS::Parser.parse_signature(copy)
          cached = @cache[path] = [text,copy,edits.map(&:last)]
        end
        output[path] = cached[1]
        marked.concat(cached[2])
      end
      @rounds << marked.sort
      output
    end

    def hook
      writer = self
      Module.new do
        define_method(:files_for) do |decisions, **opts|
          writer.overlay(super(decisions,**opts))
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require "sigfactory"
  tracer = Chain::MarkerWriter.new(JSON.parse(File.read(ARGV[0])))
  Sigfactory::Signatures::Writer.prepend(tracer.hook)
  code = Sigfactory::CLI.new.run(["rbs"])
  File.write(ARGV[1],JSON.generate(tracer.rounds))
  exit code
end
