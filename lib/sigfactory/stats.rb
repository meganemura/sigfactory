# frozen_string_literal: true
# rbs_inline: enabled

require "json"
require "rbs"
require_relative "interface_only"
require_relative "open_type"
require_relative "outline"

module Sigfactory
  # Application type, call, and verification coverage for `sigfactory stats`.
  # Pure over parsed inputs: it knows neither Steep nor Rails, and never
  # infers verification from RBS or requires Lean.
  module Stats
    EVIDENCE_FORMAT = 1 #: Integer
    EVIDENCE_PATH = ".sigfactory/verified-methods.json" #: String

    TypeCoverage = Data.define(
      :typed, #: Integer
      :total, #: Integer
      :percentage, #: Float?
      :reason, #: String?
      :files, #: Integer
      :note #: String
    )

    CallCoverage = Data.define(
      :typed, #: Integer
      :untyped, #: Integer
      :interface, #: Integer
      :error, #: Integer
      :total, #: Integer
      :percentage, #: Float?
      :reason, #: String?
      :files, #: Integer
      :unread, #: Integer
      :incomplete #: bool
    )

    VerifiedCoverage = Data.define(
      :verified, #: Integer?
      :total, #: Integer?
      :percentage, #: Float?
      :reason, #: String?
      :evidence_path, #: String
      :app, #: String?
      :app_revision, #: String?
      :revision #: String?
    )

    Report = Data.define(
      :type_coverage, #: TypeCoverage
      :call_coverage, #: CallCoverage
      :verified_coverage, #: VerifiedCoverage
      :scope #: Array[String]
    )

    TYPE_NOTE = "methods with a non-untyped return type count as typed; untyped skeletons and signatures with an untyped return type stay untyped" #: String

    # Computes type coverage over the checked Ruby files and loaded RBS texts.
    # Reuses the methods_typed / methods definition from docs/metrics.md:
    # distinct methods defined in checked files, counted as typed when their
    # signature gives a non-untyped return type.
    # @rbs ruby_files: Hash[String, String]
    # @rbs rbs_texts: Array[String]
    # @rbs hooks: Array[String]
    #: (Hash[String, String], Array[String], ?hooks: Array[String]) -> TypeCoverage
    def self.type_coverage(ruby_files, rbs_texts, hooks: [])
      methods = defined_methods(ruby_files, hooks: hooks)
      typed_keys = typed_method_keys(rbs_texts)
      total = methods.size
      typed = methods.count { typed_keys.include?(_1) }
      if total.zero?
        TypeCoverage.new(typed: 0, total: 0, percentage: nil, reason: "no application methods in checked files", files: ruby_files.size, note: TYPE_NOTE)
      else
        TypeCoverage.new(typed: typed, total: total, percentage: percent(typed, total), reason: nil, files: ruby_files.size, note: TYPE_NOTE)
      end
    end

    # Computes call coverage by summing typed, untyped, and error calls across
    # all checked files and dividing the summed totals, matching Steep 2.2
    # `steep stats --format=csv`. File percentages are never averaged.
    # @rbs call_files: Array[Hash[String, untyped]]
    #: (Array[Hash[String, untyped]]) -> CallCoverage
    def self.call_coverage(call_files)
      typed = 0
      untyped = 0
      interface = 0
      error = 0
      unread = 0
      call_files.each do |file|
        if file["status"] != "typed"
          unread += 1
          next
        end

        (file["calls"] || []).each do |entry|
          case entry["kind"]
          when "typed" then InterfaceOnly.in?(entry["receiver_type"]) ? interface += 1 : typed += 1
          when "untyped" then untyped += 1
          else error += 1
          end
        end
      end
      total = typed + interface + untyped + error
      incomplete = unread.positive?
      reason = if total.zero?
                 incomplete ? "incomplete run: #{unread} of #{call_files.size} files were not typed" : "no method calls in checked files"
               elsif incomplete
                 "incomplete run: #{unread} of #{call_files.size} files were not typed"
               end
      percentage = total.positive? ? percent(typed, total) : nil
      CallCoverage.new(typed: typed, untyped: untyped, interface: interface, error: error, total: total, percentage: percentage,
                       reason: reason, files: call_files.size, unread: unread, incomplete: incomplete)
    end

    # Reads Verified RBS Generation coverage from a verified-methods.json
    # document (format 1). Fails closed with nil percentage and a reason when
    # evidence is missing, malformed, incomplete, or does not name exactly this
    # app, by its name and its folder in the repository, at this commit. The
    # commits say nothing about edits since, so what
    # format_text prints names the commit it was measured at.
    # @rbs path: String
    # @rbs app_name: String
    # @rbs app_revision: String?
    # @rbs app_root: String?
    # @rbs sigfactory_revision: String?
    #: (String, app_name: String, ?app_revision: String?, ?app_root: String?, ?sigfactory_revision: String?) -> VerifiedCoverage
    def self.verified_coverage(path, app_name:, app_revision: nil, app_root: "", sigfactory_revision: nil)
      return unavailable(path, "no verification evidence at #{path}") unless File.file?(path)

      document = JSON.parse(File.read(path, encoding: "UTF-8"))
      return unavailable(path, "verification evidence must be a JSON object") unless document.is_a?(Hash)
      return unavailable(path, "unsupported verification evidence format #{document["format"].inspect}") unless document["format"] == EVIDENCE_FORMAT

      ev_app = document["app"]
      ev_app_rev = document["app_revision"]
      ev_rev = document["revision"]
      why = document["failure"]
      if document["measured"] != true || why
        return unavailable(path, why ? "verification did not complete: #{why}" : "verification measurement did not complete",
                           app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end

      if ev_app.nil? || ev_app.to_s.empty?
        return unavailable(path, "evidence names no app", app_revision: ev_app_rev, revision: ev_rev)
      end

      if ev_app != app_name
        return unavailable(path, "evidence is for app #{ev_app}, not #{app_name}",
                           app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end

      if app_revision.nil?
        return unavailable(path, "the app has no git commit to compare the evidence with",
                           app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end
      if ev_app_rev.nil? || ev_app_rev.to_s.empty?
        return unavailable(path, "evidence has no app_revision for HEAD #{short_rev(app_revision)}",
                           app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end
      if ev_app_rev != app_revision
        return unavailable(path, "evidence is stale: app_revision #{short_rev(ev_app_rev.to_s)} does not match HEAD #{short_rev(app_revision)}",
                           app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end

      # Two apps of one repository can have the same folder name, and they
      # share every commit.
      ev_root = document["app_root"]
      if ev_root != app_root
        named = ->(root) { root == "" ? "the repository's root" : root }
        why = ev_root.is_a?(String) ? "evidence is for the app at #{named.(ev_root)}, not #{named.(app_root)}" : "evidence does not name the app's folder in the repository"
        return unavailable(path, why, app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end

      # An installed gem has no commit of its own to compare.
      if sigfactory_revision && ev_rev != sigfactory_revision
        return unavailable(path, "evidence is stale: sigfactory revision #{ev_rev.to_s.empty? ? "(none)" : short_rev(ev_rev.to_s)} does not match #{short_rev(sigfactory_revision)}",
                           app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end

      totals = document["totals"]
      unless totals.is_a?(Hash) && totals["verified"].is_a?(Integer) && totals["generated"].is_a?(Integer)
        return unavailable(path, "verification evidence has no verified/generated totals",
                           app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end

      verified = totals.fetch("verified")
      generated = totals.fetch("generated")
      unless verified.between?(0, generated)
        return unavailable(path, "verification evidence has impossible totals: #{verified} verified of #{generated} generated",
                           app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end

      if generated.zero?
        VerifiedCoverage.new(verified: 0, total: 0, percentage: nil, reason: "no generated methods in verification evidence",
                             evidence_path: path, app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      else
        VerifiedCoverage.new(verified: verified, total: generated, percentage: percent(verified, generated), reason: nil,
                             evidence_path: path, app: ev_app, app_revision: ev_app_rev, revision: ev_rev)
      end
    rescue JSON::ParserError => e
      unavailable(path, "verification evidence cannot be parsed: #{e.message}")
    end

    # @rbs report: Report
    #: (Report) -> String
    def self.format_text(report)
      lines = [] #: Array[String]
      tc = report.type_coverage
      cc = report.call_coverage
      vc = report.verified_coverage

      lines << "Type coverage: #{format_ratio(tc.typed, tc.total, tc.percentage, tc.reason, "methods")}"
      lines << "  scope: #{tc.files} checked #{tc.files == 1 ? "file" : "files"} (#{tc.note})"
      call_line = "Call coverage: #{format_ratio(cc.typed, cc.total, cc.percentage, cc.reason, "calls")}"
      call_line = "#{call_line} [incomplete: #{cc.unread} unread]" if cc.incomplete && cc.percentage
      lines << call_line
      lines << "  breakdown: #{cc.typed} typed, #{cc.untyped} untyped, #{cc.error} error across #{cc.files} #{cc.files == 1 ? "file" : "files"}"
      lines << "  interface only: #{cc.interface} #{cc.interface == 1 ? "call" : "calls"} on a value known by the methods it needs, not counted as typed" if cc.interface.positive?
      lines << "Verified coverage: #{format_ratio(vc.verified, vc.total, vc.percentage, vc.reason, "generated methods")}"
      lines << "  measured at app commit #{short_rev(vc.app_revision.to_s)}; edits since then are not in it" if vc.percentage
      lines << "  scope: #{report.scope.empty? ? "all checked files" : report.scope.join(", ")}"
      "#{lines.join("\n")}\n"
    end

    # @rbs report: Report
    #: (Report) -> Hash[String, untyped]
    def self.to_h(report)
      tc = report.type_coverage
      cc = report.call_coverage
      vc = report.verified_coverage
      {
        "scope" => report.scope,
        "type_coverage" => {
          "typed" => tc.typed,
          "total" => tc.total,
          "percentage" => tc.percentage,
          "reason" => tc.reason,
          "files" => tc.files,
          "note" => tc.note
        },
        "call_coverage" => {
          "typed" => cc.typed,
          "untyped" => cc.untyped,
          "interface" => cc.interface,
          "error" => cc.error,
          "total" => cc.total,
          "percentage" => cc.percentage,
          "reason" => cc.reason,
          "files" => cc.files,
          "unread" => cc.unread,
          "incomplete" => cc.incomplete
        },
        "verified_coverage" => {
          "verified" => vc.verified,
          "total" => vc.total,
          "percentage" => vc.percentage,
          "reason" => vc.reason,
          "evidence_path" => vc.evidence_path,
          "app" => vc.app,
          "app_revision" => vc.app_revision,
          "revision" => vc.revision
        }
      }
    end

    # @rbs numerator: Integer
    # @rbs denominator: Integer
    #: (Integer, Integer) -> Float
    def self.percent(numerator, denominator)
      ((numerator * 100.0) / denominator).round(2).to_f
    end

    # @rbs path: String
    # @rbs reason: String
    # @rbs app: String?
    # @rbs app_revision: String?
    # @rbs revision: String?
    #: (String, String, ?app: String?, ?app_revision: String?, ?revision: String?) -> VerifiedCoverage
    def self.unavailable(path, reason, app: nil, app_revision: nil, revision: nil)
      VerifiedCoverage.new(verified: nil, total: nil, percentage: nil, reason: reason,
                           evidence_path: path, app: app, app_revision: app_revision, revision: revision)
    end

    # @rbs rev: String
    #: (String) -> String
    def self.short_rev(rev) = rev.slice(0, 8) || rev

    # @rbs numerator: Integer?
    # @rbs denominator: Integer?
    # @rbs percentage: Float?
    # @rbs reason: String?
    # @rbs unit: String
    #: (Integer?, Integer?, Float?, String?, String) -> String
    def self.format_ratio(numerator, denominator, percentage, reason, unit)
      if percentage.nil?
        detail = numerator && denominator ? "#{numerator}/#{denominator} #{unit}" : nil
        parts = [detail, reason].compact
        parts.empty? ? "N/A" : "N/A (#{parts.join("; ")})"
      else
        "#{format("%.2f%%", percentage)} (#{numerator}/#{denominator} #{unit})"
      end
    end

    # Distinct method keys (`Owner#name` / `Owner.name`) defined in the
    # checked Ruby files.
    # @rbs ruby_files: Hash[String, String]
    # @rbs hooks: Array[String]
    #: (Hash[String, String], ?hooks: Array[String]) -> Set[String]
    def self.defined_methods(ruby_files, hooks: [])
      found = Set.new #: Set[String]
      ruby_files.each_value do |text|
        Outline.of(text, hooks: hooks).each do |ns|
          owner = ns.name.delete_prefix("::")
          ns.defined_methods.each do |method|
            found << (method.singleton ? "#{owner}.#{method.name}" : "#{owner}##{method.name}")
          end
        end
      end
      found
    end

    # Distinct method keys whose RBS declaration has at least one overload
    # with a non-untyped return type.
    # @rbs rbs_texts: Array[String]
    #: (Array[String]) -> Set[String]
    def self.typed_method_keys(rbs_texts)
      typed = Set.new #: Set[String]
      rbs_texts.each do |text|
        _, _, declarations = RBS::Parser.parse_signature(text)
        collect_typed(declarations, [], typed)
      rescue RBS::ParsingError
        next
      end
      typed
    end

    # The methods that the members of a class declare, each with whether an
    # object and whether the class answers it, and its overloads. A reader or
    # a writer that a person writes as an attribute, and an alias of a method
    # of the same body, are methods as a `def` is.
    # @rbs members: Array[untyped]
    #: (Array[untyped]) -> Array[[String, bool, bool, Array[untyped]]]
    def self.declared_methods(members)
      found = members.flat_map do |member|
        case member
        when RBS::AST::Members::MethodDefinition
          [[member.name.to_s, member.instance?, member.singleton?, member.overloads.map(&:method_type)]]
        when RBS::AST::Members::Attribute
          given = RBS::Types::Function.empty(member.type)
          taken = given.update(required_positionals: [RBS::Types::Function::Param.new(name: nil, type: member.type)])
          kinds = [member.kind == :instance, member.kind == :singleton]
          rows = [] #: Array[untyped]
          rows << [member.name.to_s, *kinds, [method_type(given)]] unless member.is_a?(RBS::AST::Members::AttrWriter)
          rows << ["#{member.name}=", *kinds, [method_type(taken)]] unless member.is_a?(RBS::AST::Members::AttrReader)
          rows
        else []
        end
      end #: Array[[String, bool, bool, Array[untyped]]]
      members.grep(RBS::AST::Members::Alias).each do |member|
        old = found.find { |name, instance, singleton,| name == member.old_name.to_s && (member.instance? ? instance : singleton) } or next
        found << [member.new_name.to_s, member.instance?, member.singleton?, old.last]
      end
      found
    end

    # @rbs function: RBS::Types::Function
    #: (RBS::Types::Function) -> RBS::MethodType
    def self.method_type(function) = RBS::MethodType.new(type_params: [], type: function, block: nil, location: nil)

    # @rbs declarations: Array[untyped]
    # @rbs nesting: Array[String]
    # @rbs typed: Set[String]
    # @rbs asked: Set[String]
    # @rbs hinted: Set[String]
    #: (Array[untyped], Array[String], Set[String], ?Set[String], ?Set[String]) -> void
    def self.collect_typed(declarations, nesting, typed, asked = Set.new, hinted = Set.new)
      declarations.each do |decl|
        case decl
        when RBS::AST::Declarations::Class, RBS::AST::Declarations::Module
          name = decl.name.to_s.delete_prefix("::")
          owner = decl.name.absolute? || nesting.empty? ? name : "#{nesting.join("::")}::#{name}"
          collect_typed(decl.members, owner.split("::"), typed, asked, hinted)
          declared_methods(decl.members).each do |method, instance, singleton, types|
            returned = types.map { _1.type.return_type } #: Array[untyped]
            given = returned.reject { OpenType.untyped?(_1) }
            next if given.empty? && returned.none? { OpenType.hint?(_1) }

            # A result with no class behind it is kept apart (InterfaceOnly).
            found = if given.empty? then hinted
                    else given.all? { InterfaceOnly.in?(_1.to_s) } ? asked : typed
                    end

            found << "#{owner}##{method}" if instance
            found << "#{owner}.#{method}" if singleton
          end
        end
      end
    end
  end
end
