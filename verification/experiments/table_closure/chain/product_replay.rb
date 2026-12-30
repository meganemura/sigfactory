# frozen_string_literal: true

require "json"

module Chain
  # Overlay only in the checker's generated input. Never change the
  # product's ledger or let injected rows become new evidence.
  class ProductReplay
    attr_reader :seen, :conflicts

    def initialize(seeds)
      raise ArgumentError unless seeds.values.all? { |t| String === t && !t.strip.empty? && !t.match?(/\b(?:untyped|top|Object|BasicObject|void)\b/) }
      @seeds = seeds
      @seen = {}
      @conflicts = {}
    end

    def overlay(decisions)
      changes = {}
      %i[methods variables parameters].each do |kind|
        rows = decisions.public_send(kind)
        groups = rows.group_by { |row| key(kind,row) }
        changes[kind] = rows.map do |row|
          id = key(kind,row)
          type = @seeds[id]
          next row unless type
          if groups[id].size != 1 || (row.type && row.type != "untyped" && row.type != type)
            @conflicts[id] = true
            next row
          end
          @seen[id] = true
          row.with(type: type, reason: nil)
        end
      end
      decisions.with(**changes)
    end

    def key(kind,row)
      case kind
      when :methods then "m:#{row.owner}#{row.singleton ? "." : "#"}#{row.name}"
      when :variables then "v:#{row.owner}#{row.name}"
      when :parameters then "p:#{row.owner}##{row.method}(#{row.parameter})"
      end
    end

    def hook
      replay = self
      Module.new do
        define_method(:files_for) do |decisions, **options|
          super(replay.overlay(decisions), **options)
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require "sigfactory"
  replay = Chain::ProductReplay.new(JSON.parse(File.read(ARGV.fetch(0))))
  Sigfactory::Signatures::Writer.prepend(replay.hook)
  status = Sigfactory::CLI.new.run(["rbs"])
  File.write(ARGV.fetch(1),JSON.generate([replay.seen.keys,replay.conflicts.keys]))
  exit status
end
