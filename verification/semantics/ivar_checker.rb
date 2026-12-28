# frozen_string_literal: true

# Core Ruby instance-variable type checker matching verification/lean/CoreRuby.lean
# and verification/lean/CoreRubyPrecision.lean.
#
# Responsibility: given translated Core Ruby programs, decide whether each
# instance variable @x can be typed as the union of its reachable write RHS
# types (using receiver reachability from lib/sigfactory/receivers.rb, including
# Ruby's implicit ancestors Object/Kernel/BasicObject and unified constant
# aliases) or must be left untyped due to havoc, unresolved class aliases, or
# unknown RHS types.
#
# Boundary: does not invoke Steep; literal types are inferred directly and
# non-literal RHS expressions are treated as unknown unless an external
# type oracle (representing Steep's hypothesis Γ) is supplied.

require "digest"
require "json"
require "open3"
require "tempfile"
require_relative "../../lib/sigfactory/core/plan_builder"

module Sigfactory
  module Semantics
    IvarResult = Data.define(:klass, :name, :types, :havocs) do
      def untyped?
        types.nil?
      end
    end

    class IvarChecker < PlanBuilder
      def initialize(expr_oracle: nil)
        @expr_oracle = expr_oracle
      end

      LEAN_RUN = File.expand_path("../../bin/lean-run", __dir__)
      LEAN_CORE = File.expand_path("../lean/CoreRuby.lean", __dir__)
      LEAN_CHECKER = File.expand_path("../lean/CoreRubyCheck.lean", __dir__)

      def self.lean_digest
        Digest::SHA256.file(LEAN_CORE).hexdigest
      end

      def check_source(source)
        program = Translator.new.translate(source)
        check_program(program)
      end

      def check_program_lean(program, hypotheses: [])
        plan = build_plan(program, hypotheses: hypotheses)
        return {} if plan["queries"].empty?

        out = self.class.run_lean_json(plan)
        parse_lean_results(out["results"])
      end

      def check_results_lean(program, hypotheses: [], translator: nil)
        plan = build_result_plan(program, hypotheses: hypotheses, translator: translator)
        return {} if plan["queries"].empty?

        out = self.class.run_lean_json(plan)
        out["results"].each_with_object({}) do |r, h|
          h[[r["klass"], r["method"]]] = r["types"]&.map(&:to_sym)
        end
      end

      def self.run_lean_batch(id_to_plan)
        payload = { "plans" => id_to_plan.map { |id, plan| plan.merge("id" => id.to_s) } }
        out = run_lean_json(payload)
        out["plans"].each_with_object({}) do |entry, acc|
          acc[entry["id"]] = entry["results"].each_with_object({}) do |r, h|
            h[[r["klass"], r["ivar"]]] = r["types"]&.map(&:to_sym)
          end
        end
      end

      def self.run_lean_json(payload)
        Tempfile.create(["coreruby-plan", ".json"]) do |f|
          f.write(JSON.generate(payload))
          f.flush
          stdout, stderr, status = Open3.capture3("ruby", LEAN_RUN, LEAN_CHECKER, f.path)
          raise "CoreRubyCheck failed: #{stderr}" unless status.success?

          parsed = JSON.parse(stdout.lines.last.to_s)
          digest = lean_digest
          attach = lambda do |rows|
            rows.each do |r|
              r["provenance"] = (r["provenance"] || {}).merge("lean_digest" => digest)
            end
          end
          if parsed["results"].is_a?(Array)
            attach.call(parsed["results"])
          elsif parsed["plans"].is_a?(Array)
            parsed["plans"].each { |p| attach.call(p["results"]) if p["results"].is_a?(Array) }
          end
          parsed
        end
      end

      def parse_lean_results(rows)
        rows.each_with_object({}) do |r, acc|
          acc[[r["klass"], r["ivar"]]] = IvarResult.new(
            klass: r["klass"],
            name: r["ivar"],
            types: r["types"]&.map(&:to_sym),
            havocs: []
          )
        end
      end

      def check_program(program)
        defined_names = (
          program.classes.map(&:name) +
          program.modules.map(&:name) +
          IMPLICIT_CLASSES.to_a +
          IMPLICIT_MODULES.to_a
        ).to_set

        # Unify constant aliases (e.g. M2 = N, B2 = Base, Box = Crate) into one
        # canonical node so reopening or including an alias reaches the same node.
        uf = {}
        find = lambda do |n|
          uf[n] = n unless uf.key?(n)
          uf[n] = find.call(uf[n]) while uf[n] != n && uf[uf[n]] != uf[n]
          uf[n]
        end
        unite = lambda do |a, b|
          ra = find.call(a)
          rb = find.call(b)
          uf[ra] = rb if ra != rb
        end

        extra_havocs = []
        used_tails = class_like_tails(program)
        program.const_aliases.each do |ca|
          if defined_names.include?(ca.target)
            unite.call(ca.name, ca.target)
          elsif !used_tails.include?(tail(ca.name))
            # An alias of a value the program does not define as a class or module
            # (e.g. `LIMIT = OTHER_LIMIT`) changes no class unless the alias is used
            # where a class or module goes. tail compares by the last segment, so a
            # use written relative to a nesting still counts.
            next
          else
            extra_havocs << Havoc.new(
              reason: "unresolved_const_alias:#{ca.name}=#{ca.target}",
              node_class: "Prism::ConstantWriteNode",
              line: 0
            )
          end
        end

        all_havocs = program.havocs + extra_havocs

        # Build receiver hierarchy with Ruby's implicit ancestors:
        # every class descends from Object < BasicObject, and Object includes Kernel.
        obj_c = find.call("Object")
        basic_c = find.call("BasicObject")
        kernel_c = find.call("Kernel")

        parents = { obj_c => basic_c, basic_c => nil }
        modules = Set[kernel_c]
        mixins = Hash.new { |h, k| h[k] = [] }
        mixins[obj_c] << kernel_c

        program.modules.each do |mod|
          modules << find.call(mod.name)
        end
        program.classes.each do |cls|
          c = find.call(cls.name)
          next if c == obj_c || c == basic_c

          sup = cls.superclass
          parents[c] = sup.nil? ? obj_c : find.call(sup)
        end
        program.mixins.each do |m|
          next if m.kind == :extend

          mixins[find.call(m.host)] << find.call(m.target)
        end

        hierarchy = Sigfactory::Receivers.hierarchy(
          parents: parents,
          modules: modules,
          mixins: mixins,
          closed: parents.keys.to_set,
          open: Set.new
        )

        # Collect instance-method writes per canonical owner.
        writes_by_owner = Hash.new { |h, k| h[k] = Hash.new { |h2, k2| h2[k2] = [] } }
        program.classes.each do |cls|
          owner = find.call(cls.name)
          cls.methods.each { |m| collect_writes(m.body, writes_by_owner[owner]) }
          cls.body_exprs.each { |e| collect_writes(e, writes_by_owner[owner]) }
        end
        program.modules.each do |mod|
          owner = find.call(mod.name)
          mod.methods.each { |m| collect_writes(m.body, writes_by_owner[owner]) }
          mod.body_exprs.each { |e| collect_writes(e, writes_by_owner[owner]) }
        end

        top_writes = Hash.new { |h, k| h[k] = [] }
        program.top_level.each { |e| collect_writes(e, top_writes) }

        havoc_ats = []
        program.classes.each do |cls|
          cls.methods.each { |m| collect_havoc_ats(m.body, havoc_ats) }
          cls.body_exprs.each { |e| collect_havoc_ats(e, havoc_ats) }
        end
        program.modules.each do |mod|
          mod.methods.each { |m| collect_havoc_ats(m.body, havoc_ats) }
          mod.body_exprs.each { |e| collect_havoc_ats(e, havoc_ats) }
        end
        program.top_level.each { |e| collect_havoc_ats(e, havoc_ats) }

        candidates = (parents.keys + modules.to_a).uniq
        results = {}
        program.classes.each do |cls|
          canon = find.call(cls.name)
          desc = descendants_of(parents, mixins, canon, candidates)
          scoped_havocs = havoc_ats.select do |ha|
            host_canon = find.call(ha.host)
            desc.any? { |d| reaches?(hierarchy, d, host_canon) }
          end
          class_havocs = all_havocs + scoped_havocs
          own_names = writes_by_owner[canon].keys
          own_names.each do |ivar_name|
            if !class_havocs.empty?
              results[[cls.name, ivar_name]] = IvarResult.new(
                klass: cls.name,
                name: ivar_name,
                types: nil,
                havocs: class_havocs
              )
              next
            end

            rhss = []
            writes_by_owner.each do |writer, ivar_map|
              next unless ivar_map.key?(ivar_name)

              if reaches?(hierarchy, canon, writer)
                rhss.concat(ivar_map[ivar_name])
              end
            end
            rhss.concat(top_writes[ivar_name])

            tys = rhss.map { |rhs| infer_expr_ty(rhs) }
            if tys.any?(&:nil?)
              results[[cls.name, ivar_name]] = IvarResult.new(
                klass: cls.name,
                name: ivar_name,
                types: nil,
                havocs: []
              )
            else
              results[[cls.name, ivar_name]] = IvarResult.new(
                klass: cls.name,
                name: ivar_name,
                types: tys.uniq.sort_by(&:to_s),
                havocs: []
              )
            end
          end
        end
        results
      end

      private

      def infer_expr_ty(expr)
        return @expr_oracle.call(expr) if @expr_oracle

        case expr
        when Lit
          expr.ty == :unknown ? nil : expr.ty
        when Given
          expr.ty == "untyped" || expr.ty == "unknown" ? nil : expr.ty.to_sym
        when Seq
          expr.exprs.empty? ? :nil : infer_expr_ty(expr.exprs.last)
        else
          nil
        end
      end
    end
  end
end
