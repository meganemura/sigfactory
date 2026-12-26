# frozen_string_literal: true
# rbs_inline: enabled

require "digest"
require "json"

module Sigfactory
  # The reporter only reads evidence. A human review never affects inference.
  class PremiseRoots
    class Invalid < StandardError; end

    # @rbs @groups: Hash[String, Array[String]]
    # @rbs @reviews: Hash[String, untyped]
    # @rbs @lock: String
    # @rbs @stamp: String
    # @rbs @hand: Hash[String, String]
    # @rbs @columns: Hash[String, Array[Integer]]
    # @rbs @declarations: Hash[String, Array[String]]
    # @rbs @covered: Hash[String, bool]

    # @rbs root: String
    def initialize(root) #: void
      @groups = {}
      @hand = {}
      @covered = {}
      @columns = {}
      @declarations = {}
      lock = File.join(root, "Gemfile.lock")
      @lock = File.file?(lock) ? File.read(lock) : ""
      @stamp = Digest::SHA256.hexdigest(RUBY_DESCRIPTION + "\n" + @lock)
      path = File.join(root, ".sigfactory", "premises.json")
      reviews = JSON.parse(File.file?(path) ? File.read(path) : "{}") #: Object
      raise Invalid, "expected an object in #{path}" unless Hash === reviews
      @reviews = reviews
    rescue JSON::ParserError => e
      raise Invalid, "invalid premises.json: #{e.message}"
    end

    # Leaks omit columns. Index the original claims before reading the reports.
    #: (HandLines::Claim) -> void
    def declare(claim)
      key = JSON.generate([claim.path, claim.line, claim.type, claim.subject])
      (@columns[key] ||= []) << claim.column
    end

    # @rbs row: Hash[String, untyped]
    #: (Hash[String, untyped]) -> void
    def add(row)
      site = row.values_at("path", "line", "column").compact.join(":")
      if row.key?("agree")
        @hand[declaration(row, row.fetch("of"), row["column"])] = row.fetch("message")
      elsif row.key?("what")
        subject = row.fetch("subject")
        at = row["at"] || subject
        source = row["kind"] == "unread" ? "unknown" : "application"
        key = JSON.generate([source, at, row.fetch("kind"), row.fetch("what")])
        (@groups[key] ||= []) << subject
        lookup = JSON.generate([row["path"], row["line"], row["type"], subject])
        columns = row["column"] ? [row["column"]] : @columns.fetch(lookup, [nil])
        columns.each do |column|
          location = declaration(row, subject, column)
          @covered[location] = true
          (@declarations[key] ||= []) << location
        end
      else
        method = row["method"].to_s
        kind = if !site.empty? || row.key?("types") || method.match?(/\A(?:\d+ |a method written -> void)/)
          "application"
        elsif method.match?(/[.#]/)
          "library"
        else
          "unknown"
        end
        key = JSON.generate([kind, site, "assumed", row["assumed"] || row.fetch("message")])
        subjects = row["types"] || [method]
        (@groups[key] ||= []).concat(subjects)
      end
    end

    # @rbs json: bool
    #: (json: bool) -> Array[String]
    def lines(json:)
      groups = @groups.dup
      declarations = @declarations.dup
      @hand.each do |location, message|
        next if @covered[location]

        subject = JSON.parse(location).fetch("subject")
        key = JSON.generate(["unknown", subject, "hand", message])
        groups[key] = [subject]
        (declarations[key] ||= []) << location
      end
      groups.map { |key, names| entry(key, names.uniq.sort, declarations.fetch(key, []).uniq.sort) }
        .sort_by { |item| [-(item[:count] || -1), item[:id]] }
        .map { |item| json ? JSON.generate(item) : describe(item) }
    end

    private

    #: (Hash[String, untyped], String, Integer?) -> String
    def declaration(row, subject, column)
      JSON.generate({ path: row["path"], line: row["line"], column:, type: row["type"], subject: })
    end

    # @rbs key: String
    # @rbs names: Array[String]
    #: (String, Array[String], Array[String]) -> Hash[Symbol, untyped]
    def entry(key, names, locations)
      source, site, kind, premise = JSON.parse(key)
      id = Digest::SHA256.hexdigest(JSON.generate([key, names]))
      review = @reviews[id]
      count = if names == [""] || names.first.to_s.start_with?("a method written -> void")
        nil
      elsif names.size == 1 && names.fetch(0).match?(/\A\d+ /)
        names.fetch(0).to_i
      else
        names.size
      end
      status = source == "unknown" ? "unknown" : "open"
      versions = {} #: Hash[String, String]
      if source == "library" && Hash === review && review["stamp"] == @stamp && String === review["evidence"] && !review["evidence"].strip.empty?
        gem = review["gem"].to_s
        version = gem == "ruby" ? RUBY_VERSION : @lock[/^    #{Regexp.escape(gem)} \(([^)]+)\)$/, 1]
        if version && !gem.empty? && version == review["version"]
          versions[gem] = version
          status = "reviewed"
        end
      end
      check = case source
      when "library" then "Read the locked implementation and check overrides for #{names.first}."
      when "application" then "Check the inputs at #{site.empty? ? names.first : site} or guard the boundary."
      else "Trace the caller and value before relying on this type."
      end
      failure = if kind == "assumed"
        "The following condition fails: #{premise}"
      elsif source == "unknown"
        "Unknown. #{premise}"
      else
        "A value outside the written type reaches the claim. #{premise}"
      end
      { id:, failure:, source:, status:, count:, subjects: names, declarations: locations.map { JSON.parse(_1) }, site:, kind:, premise:, check:, stamp: @stamp, versions: }
    end

    # @rbs item: Hash[Symbol, untyped]
    #: (Hash[Symbol, untyped]) -> String
    def describe(item)
      where = item[:site].empty? ? item[:subjects].first : item[:site]
      references = item[:declarations].map do |decl|
        " | #{decl["path"]}:#{decl["line"]}:#{decl["column"]} #{decl["subject"]} (#{decl["type"]})"
      end.join
      "#{item[:source]} #{item[:status]} #{item[:count] || "unknown"} | #{where} | #{item[:failure]} | #{item[:check]}#{references}".gsub(/[\r\n]+/, " ")
    end
  end
end
