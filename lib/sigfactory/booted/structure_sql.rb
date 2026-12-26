# frozen_string_literal: true
# rbs_inline: enabled

# The tables that a db/structure.sql written by pg_dump defines.
#
# Pure: the text in, each table with its columns, keys, and foreign keys
# out, every type and default as PostgreSQL spells it. It is no parser of
# SQL. It knows the forms pg_dump writes, and says which table, or that the
# whole text, holds a form it does not know.

require "strscan"

module Sigfactory
  class StructureSql
    # A column as its line says it. default is the text of the expression.
    Column = Data.define(
      :name, #: String
      :type, #: String
      :null, #: bool
      :default, #: String?
      :collation, #: String?
      :generated, #: String?
      :identity #: bool
    )

    # A foreign key of one or more columns.
    ForeignKey = Data.define(
      :columns, #: Array[String]
      :table, #: String
      :keys, #: Array[String]
      :valid, #: bool
      :deferrable #: Symbol | false
    )

    # A table with what later statements add to it.
    Table = Data.define(
      :columns, #: Array[StructureSql::Column]
      :keys, #: Array[String]
      :foreign_keys #: Array[StructureSql::ForeignKey]
    )

    class Unknown < StandardError; end

    # A name, quoted or not.
    NAME = /(?:"(?:[^"]|"")+"|\w+)/ #: Regexp

    # The statements that change no column of a table.
    SILENT = /\A(?:
      SET\s|SELECT\s+pg_catalog\.|COMMENT\s+ON\s|INSERT\s+INTO\s+(?:"?\w+"?\.)?"?schema_migrations"?\s|
      GRANT\s|REVOKE\s|
      CREATE\s+(?:UNIQUE\s+)?INDEX\s|
      CREATE\s+(?:OR\s+REPLACE\s+)?(?:CONSTRAINT\s+)?(?:EVENT\s+)?
        (?:EXTENSION|SCHEMA|SEQUENCE|FUNCTION|PROCEDURE|AGGREGATE|TRIGGER|POLICY|STATISTICS|RULE|COLLATION|CAST|OPERATOR|TEXT\s+SEARCH|PUBLICATION|SUBSCRIPTION)\s|
      ALTER\s+(?:SEQUENCE|INDEX|FUNCTION|EXTENSION|SCHEMA|OPERATOR|TEXT\s+SEARCH|PUBLICATION|SUBSCRIPTION|STATISTICS|DEFAULT\s+PRIVILEGES)\s
    )/xi #: Regexp

    # What an ALTER TABLE does that changes no column.
    SILENT_ALTER = /\A(?:
      ADD\s+CONSTRAINT\s+#{NAME}\s+(?:UNIQUE|CHECK|EXCLUDE)\b|
      ATTACH\s+PARTITION|CLUSTER\s|ENABLE\s|DISABLE\s|FORCE\s|NO\s+FORCE\s|OWNER\s|REPLICA\s|VALIDATE\s|
      ALTER\s+COLUMN\s+#{NAME}\s+SET\s+(?:STATISTICS|STORAGE|COMPRESSION)\b
    )/xi #: Regexp

    # A name that may give its schema too.
    PATH = /#{NAME}(?:\.#{NAME})?/ #: Regexp
    # What ends the type of a column.
    CLAUSE = /(?:COLLATE|CONSTRAINT|DEFAULT|NOT|NULL|GENERATED|STORAGE|COMPRESSION|CHECK|PRIMARY|REFERENCES|UNIQUE)\b/ #: Regexp

    attr_reader :tables #: Hash[String, Table]
    attr_reader :enums #: Set[String]
    # The type each domain stands on.
    attr_reader :domains #: Hash[String, String]
    # The other types the text makes.
    attr_reader :made #: Set[String]
    # Why each table that the text names is not settled by it.
    attr_reader :unsettled #: Hash[String, String]

    # Raises Unknown for a statement of a form it does not know, since that
    # may change any table.
    # @rbs text: String
    #: (String) -> void
    def initialize(text)
      @tables = {}
      @enums = Set.new
      @domains = {}
      @made = Set.new
      @unsettled = {}
      StructureSql.split(text, ";").each { statement(_1) }
    end

    # The parts of a text between a separator that stands in no string, no
    # quoted name, no comment, and no parentheses. Comments and the lines
    # that speak to psql are left out.
    # @rbs text: String
    # @rbs separator: String
    #: (String, String) -> Array[String]
    def self.split(text, separator)
      scanner = StringScanner.new(text)
      parts = [+""]
      depth = 0
      until scanner.eos?
        last = parts.last || raise
        if scanner.skip(/--[^\n]*|\/\*.*?\*\//m)
          last << " "
        elsif scanner.beginning_of_line? && last.strip.empty? && scanner.skip(/\\[^\n]*/)
          next
        elsif (quoted = scanner.scan(/\b[eE]'(?:[^'\\]|\\.|'')*'|'(?:[^']|'')*'|"(?:[^"]|"")*"/m))
          last << quoted
        elsif (tag = scanner.scan(/\$(?:[A-Za-z_]\w*)?\$/))
          body = scanner.scan_until(/#{Regexp.escape(tag)}/) or raise Unknown, "a text in #{tag} has no end"
          last << tag << body
        elsif depth.zero? && scanner.skip(/#{Regexp.escape(separator)}/)
          parts << +""
        else
          # A run of plain text, or one character that stands for itself.
          piece = scanner.scan(/[\w \n]+/) || scanner.getch.to_s
          depth += 1 if piece == "("
          depth -= 1 if piece == ")"
          last << piece
        end
      end
      parts.map(&:strip).reject(&:empty?)
    end

    # A name as PostgreSQL reads it. One in the schema public is named
    # without it, as the default search path finds it.
    # @rbs written: String
    #: (String) -> String
    def self.named(written)
      written.scan(NAME).map { |part| part = part.to_s; part.start_with?('"') ? part[1..-2].to_s.gsub('""', '"') : part.downcase }.join(".").delete_prefix("public.")
    end

    private

    # @rbs text: String
    #: (String) -> void
    def statement(text)
      case text
      when SILENT then nil
      when /\ACREATE\s+(?:UNLOGGED\s+)?TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?(#{PATH})\s*(.*)\z/mio
        create(StructureSql.named($1.to_s), $2.to_s)
      when /\AALTER\s+(?:FOREIGN\s+)?TABLE\s+(?:ONLY\s+)?(#{PATH})\s+(.*)\z/mio
        alter(StructureSql.named($1.to_s), $2.to_s)
      when /\ACREATE\s+TYPE\s+(#{PATH})\s+AS\s+ENUM\b/io then @enums << StructureSql.named($1.to_s)
      when /\ACREATE\s+TYPE\s+(#{PATH})/io then @made << StructureSql.named($1.to_s)
      when /\ACREATE\s+DOMAIN\s+(#{PATH})\s+AS\s+(.*)\z/mio
        @domains[StructureSql.named($1.to_s)] = type_and_rest($2.to_s).first
      when /\ACREATE\s+(?:OR\s+REPLACE\s+)?(?:MATERIALIZED\s+|FOREIGN\s+)?(VIEW|TABLE)\s+(#{PATH})/io
        kind, name = $1.to_s.downcase, $2.to_s
        leave(StructureSql.named(name), "it is a #{kind == "view" ? "view" : "foreign table"}")
      else raise Unknown, "it has a statement of a form not known here: #{text.lines.first.to_s.strip[0, 80]}"
      end
    end

    # @rbs table: String
    # @rbs reason: String
    #: (String, String) -> void
    def leave(table, reason)
      @unsettled[table] ||= reason
      @tables.delete(table)
    end

    # @rbs table: String
    # @rbs text: String
    #: (String, String) -> void
    def create(table, text)
      return leave(table, "it takes its columns from another table") unless text.start_with?("(")

      body, rest = parenthesized(text)
      return leave(table, "it takes columns from another table") if rest.match?(/\bINHERITS\b/i)

      columns = StructureSql.split(body, ",").reject { _1.match?(/\ACONSTRAINT\s+#{NAME}\s+(?:CHECK|NOT\s+NULL)\b/io) }.map { column(_1) }
      @tables[table] = Table.new(columns: columns, keys: [], foreign_keys: [])
    rescue Unknown => e
      leave(table, e.message)
    end

    # What stands in the parentheses that open the text, and what follows.
    # @rbs text: String
    #: (String) -> [String, String]
    def parenthesized(text)
      scanner = StringScanner.new(text)
      depth = 0
      until scanner.eos?
        next if scanner.skip(/'(?:[^']|'')*'|"(?:[^"]|"")*"|[^'"()]+/m)

        depth += scanner.getch == "(" ? 1 : -1
        return [text.byteslice(1, scanner.pos - 2).to_s, scanner.rest] if depth.zero?
      end
      raise Unknown, "its parentheses do not close"
    end

    # @rbs text: String
    #: (String) -> Column
    def column(text)
      name = text[/\A#{NAME}/o] or raise Unknown, "it has a line of a form not known here: #{text[0, 80]}"
      # A table constraint, which pg_dump writes elsewhere, may name a key.
      raise Unknown, "it has the constraint #{text[0, 80]}" if name.match?(/\A(?:CONSTRAINT|PRIMARY|UNIQUE|FOREIGN|EXCLUDE|LIKE|CHECK)\z/)

      type, rest = type_and_rest(text.delete_prefix(name).strip)
      null = true
      identity = false
      default = collation = generated = nil #: String?
      until rest.empty?
        case rest
        when /\ACOLLATE\s+(#{PATH})\s*(.*)\z/mo then collation, rest = StructureSql.named($1.to_s).delete_prefix("pg_catalog."), $2.to_s
        when /\A(?:CONSTRAINT\s+#{NAME}\s+)?NOT\s+NULL\s*(.*)\z/mo then null, rest = false, $1.to_s
        when /\ADEFAULT\s+(.*)\z/m then default, rest = expression($1.to_s)
        when /\AGENERATED\s+ALWAYS\s+AS\s*(\(.*)\z/m
          generated, rest = parenthesized($1.to_s)
          rest = rest.strip.sub(/\A(?:STORED|VIRTUAL)\s*/, "")
        else raise Unknown, "its column #{name} has a clause not known here: #{rest[0, 80]}"
        end
      end
      Column.new(name: name.start_with?('"') ? StructureSql.named(name) : name, type: type, null: null, default: default, collation: collation, generated: generated, identity: identity)
    end

    # @rbs text: String
    #: (String) -> [String, String]
    def type_and_rest(text)
      at = text.index(/(?<=\s)#{CLAUSE}/o)
      at ? [text[0...at].to_s.strip, text[at..].to_s] : [text.strip, ""]
    end

    # An expression up to the clause after it, which stands in no string
    # and no parentheses.
    # @rbs text: String
    #: (String) -> [String, String]
    def expression(text)
      scanner = StringScanner.new(text)
      depth = 0
      spaced = false
      until scanner.eos?
        return [text.byteslice(0, scanner.pos).to_s.strip, scanner.rest] if depth.zero? && spaced && scanner.match?(/(?:NOT\s+NULL|CONSTRAINT|COLLATE|GENERATED)\b/)


        spaced = !scanner.skip(/\s+/).nil?
        next if spaced || scanner.skip(/[eE]?'(?:[^']|'')*'|"(?:[^"]|"")*"|\w+/m)

        case scanner.getch
        when "(", "[" then depth += 1
        when ")", "]" then depth -= 1
        end
      end
      [text.strip, ""]
    end

    # @rbs table: String
    # @rbs text: String
    #: (String, String) -> void
    def alter(table, text)
      held = @tables[table]
      return if @unsettled.key?(table)

      case text
      when SILENT_ALTER then nil
      when /\AADD\s+CONSTRAINT\s+#{NAME}\s+PRIMARY\s+KEY\s*(\(.*)\z/mio
        # INCLUDE columns, which stand after these, are no part of the key.
        held&.keys&.replace(names(parenthesized($1.to_s).first))
      when /\AADD\s+CONSTRAINT\s+#{NAME}\s+FOREIGN\s+KEY\s*(\(.*)\z/mio
        columns, rest = parenthesized($1.to_s)
        target = rest.match(/\A\s*REFERENCES\s+(#{PATH})\s*(\(.*)\z/mio) or raise Unknown, "a foreign key of #{table} names no column"
        keys, rest = parenthesized(target[2].to_s)
        held&.foreign_keys&.push(ForeignKey.new(columns: names(columns), table: StructureSql.named(target[1].to_s), keys: names(keys),
                                                valid: !rest.match?(/\bNOT\s+VALID\b/i), deferrable: deferrable(rest)))
      when /\AALTER\s+COLUMN\s+(#{NAME})\s+SET\s+DEFAULT\s+(.*)\z/mio
        value = $2.to_s
        change(table, $1.to_s) { _1.with(default: value) }
      when /\AALTER\s+COLUMN\s+(#{NAME})\s+SET\s+NOT\s+NULL\z/mio
        change(table, $1.to_s) { _1.with(null: false) }
      when /\AALTER\s+COLUMN\s+(#{NAME})\s+ADD\s+GENERATED\s/mio
        change(table, $1.to_s) { _1.with(identity: true) }
      else leave(table, "it is changed by a form not known here: #{text[0, 80]}")
      end
    end

    # @rbs clauses: String
    #: (String) -> (Symbol | false)
    def deferrable(clauses)
      return false unless clauses.match?(/(?<!NOT )\bDEFERRABLE\b/i)

      clauses.match?(/\bINITIALLY\s+DEFERRED\b/i) ? :deferred : :immediate
    end

    # @rbs list: String
    #: (String) -> Array[String]
    def names(list) = StructureSql.split(list, ",").map { StructureSql.named(_1) }

    # @rbs table: String
    # @rbs written: String
    #: (String, String) { (Column) -> Column } -> void
    def change(table, written)
      name = StructureSql.named(written)
      held = @tables[table] or return
      at = held.columns.index { _1.name == name } or return leave(table, "its column #{name} is changed and not defined")
      held.columns[at] = yield(held.columns.fetch(at))
    end
  end
end
