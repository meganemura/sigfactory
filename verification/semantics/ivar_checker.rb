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
require_relative "translator"
require_relative "../../lib/sigfactory/receivers"

module Sigfactory
  module Semantics
    IvarResult = Data.define(:klass, :name, :types, :havocs) do
      def untyped?
        types.nil?
      end
    end

    class IvarChecker
      IMPLICIT_CLASSES = %w[Object BasicObject].to_set.freeze
      IMPLICIT_MODULES = %w[Kernel].to_set.freeze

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

      # Builds the JSON plan consumed by verification/lean/CoreRubyCheck.lean,
      # which evaluates Sigfactory.CoreRuby.inferIvarType — the exact same
      # function proved sound by Sigfactory.CoreRuby.inferIvarType_sound.
      def build_plan(program, hypotheses: [])
        hyps = hypotheses.map(&:to_s)
        lib_frame = hyps.include?("H_lib_ivar_frame")
        defined_names = (
          program.classes.map(&:name) +
          program.modules.map(&:name) +
          IMPLICIT_CLASSES.to_a +
          IMPLICIT_MODULES.to_a
        ).to_set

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

        obj_c = find.call("Object")
        basic_c = find.call("BasicObject")
        kernel_c = find.call("Kernel")

        parents = { obj_c => basic_c, basic_c => nil }
        modules = Set[kernel_c]
        mixins = Hash.new { |h, k| h[k] = [] }
        mixins[obj_c] << kernel_c

        program.modules.each { |mod| modules << find.call(mod.name) }
        external_leaves = []
        program.classes.each do |cls|
          c = find.call(cls.name)
          next if c == obj_c || c == basic_c

          sup = cls.superclass
          sup_c = sup.nil? ? obj_c : find.call(sup)
          parents[c] = sup_c
          if lib_frame && sup && !defined_names.include?(sup) && !parents.key?(sup_c)
            parents[sup_c] = obj_c
            external_leaves << sup_c
          end
        end
        program.mixins.each do |m|
          next if m.kind == :extend

          target_c = find.call(m.target)
          mixins[find.call(m.host)] << target_c
          if lib_frame && !defined_names.include?(m.target) && !modules.include?(target_c)
            modules << target_c
            external_leaves << target_c
          end
        end

        hierarchy = Sigfactory::Receivers.hierarchy(
          parents: parents,
          modules: modules,
          mixins: mixins,
          closed: parents.keys.to_set,
          open: Set.new
        )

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

        all_owners = (
          writes_by_owner.keys +
          program.classes.map { |c| find.call(c.name) } +
          program.modules.map { |m| find.call(m.name) } +
          external_leaves +
          [obj_c, basic_c, kernel_c]
        ).uniq
        reach = {}
        sub = {}
        queries = []
        program.classes.each do |cls|
          canon = find.call(cls.name)
          reach[canon] ||= all_owners.select { |w| reaches?(hierarchy, canon, w) }
          sub[canon] ||= descendants_of(parents, mixins, canon, all_owners)
          writes_by_owner[canon].each_key do |ivar_name|
            queries << { "klass" => cls.name, "canon" => canon, "ivar" => ivar_name }
          end
        end

        lean_classes = []
        program.classes.each do |cls|
          methods = cls.methods.map { |m| { "name" => m.name.to_s, "body" => expr_to_json(m.body, find) } }
          unless cls.body_exprs.empty?
            methods << { "name" => "__body__", "body" => expr_to_json(Seq.new(exprs: cls.body_exprs), find) }
          end
          lean_classes << {
            "name" => find.call(cls.name),
            "superclass" => cls.superclass ? find.call(cls.superclass) : nil,
            "methods" => methods
          }
        end
        program.modules.each do |mod|
          methods = mod.methods.map { |m| { "name" => m.name.to_s, "body" => expr_to_json(m.body, find) } }
          unless mod.body_exprs.empty?
            methods << { "name" => "__body__", "body" => expr_to_json(Seq.new(exprs: mod.body_exprs), find) }
          end
          lean_classes << {
            "name" => find.call(mod.name),
            "superclass" => nil,
            "methods" => methods
          }
        end

        top_level = program.top_level.map { |e| expr_to_json(e, find) }
        program.mixins.each do |m|
          next if m.kind == :extend

          top_level << { "tag" => "mixin", "host" => find.call(m.host), "mod" => find.call(m.target) }
        end
        program.const_aliases.each do |ca|
          next unless defined_names.include?(ca.target)

          top_level << { "tag" => "const_alias", "name" => find.call(ca.name), "target" => find.call(ca.target) }
        end
        # A literal alias adds no write, so the ivar rule reads past it, but it
        # changes which body a method name runs: the result rule refuses any
        # program that holds one (Program.hasAlias), and so must see each.
        program.aliases.each do |al|
          top_level << { "tag" => "alias_method", "target" => find.call(al.owner),
                         "new_name" => al.new_name.to_s, "old_name" => al.old_name.to_s }
        end
        all_havocs.each do |h|
          top_level << { "tag" => "havoc", "reason" => h.reason.to_s }
        end

        {
          "rule" => "ivar",
          "hypotheses" => hyps,
          "program" => { "classes" => lean_classes, "top_level" => top_level },
          "reach" => reach,
          "sub" => sub,
          "queries" => queries
        }
      end

      def check_program_lean(program, hypotheses: [])
        plan = build_plan(program, hypotheses: hypotheses)
        return {} if plan["queries"].empty?

        out = self.class.run_lean_json(plan)
        parse_lean_results(out["results"])
      end

      # Builds the plan of the method result rule (Sigfactory.CoreRuby.inferResultType,
      # proved by inferResultType_sound) on the same program, reach, and sub as the
      # ivar plan. build_plan writes program.classes first and in order, each under
      # its canonical name, so a class's canon is read from there rather than from a
      # second union of the constant aliases, which could pick another root.
      #
      # The translator says which method bodies it kept value-exact
      # (Translator#exact_results), and which names a class body passes to a call
      # on self (Translator#body_names). A method gets no result when its body is
      # not value-exact, or when code outside the translation may define its name
      # ahead of the def for an object of a class in sub(c): a body name of a
      # class or module in sub(c), or a module from outside the program that one
      # of them includes below c or prepends. Such a method keeps its writes, for
      # the ivar part of the rule, and ends in a literal no typer reads, so the
      # rule gives it no result and no caller of it one either. Without a
      # translator, every result is refused.
      def build_result_plan(program, hypotheses: [], translator: nil)
        base = build_plan(program, hypotheses: hypotheses)
        lean_classes = base["program"]["classes"]
        exact = translator ? translator.exact_results : Set.new
        owners = program.classes.map { |c| [c.name, c.methods] } + program.modules.map { |m| [m.name, m.methods] }
        canon_of = {}
        owners.each_with_index { |(name, _), i| canon_of[name] = lean_classes[i]["name"] }
        defined = owners.map(&:first).to_set
        names_by_canon = Hash.new { |h, k| h[k] = Set.new }
        (translator ? translator.body_names : {}).each { |owner, names| names_by_canon[canon_of.fetch(owner, owner)].merge(names) }
        outside_mixins = program.mixins.reject { |m| m.kind == :extend || defined.include?(m.target) }
        owners.each_with_index do |(name, methods), i|
          canon = lean_classes[i]["name"]
          below = Array(base["sub"][canon] || [canon]).to_set
          # What sits ahead of c's def for an object of a class in sub(c): those
          # classes, the modules mixed into them below c or prepended to c, and,
          # transitively, the modules mixed into those modules.
          ahead = below.dup
          loop do
            grown = program.mixins.reject { _1.kind == :extend }.filter_map do |mx|
              host = canon_of.fetch(mx.host, mx.host)
              target = canon_of.fetch(mx.target, mx.target)
              next unless ahead.include?(host) && (host != canon || mx.kind == :prepend)

              target unless ahead.include?(target)
            end
            break if grown.empty?

            ahead.merge(grown)
          end
          methods.each_with_index do |m, j|
            mname = m.name.to_s
            shadowed = ahead.any? { |d| names_by_canon[d].include?(mname) } ||
                       outside_mixins.any? { |mx| ahead.include?(canon_of.fetch(mx.target, mx.target)) }
            next if exact.include?([name, mname]) && !shadowed

            row = lean_classes[i]["methods"][j]
            row["body"] = { "tag" => "seq", "exprs" => [row["body"], { "tag" => "lit", "ty" => "unknown" }] }
          end
        end
        seen = Set.new
        queries = []
        program.classes.each_with_index do |cls, i|
          canon = lean_classes[i]["name"]
          cls.methods.each do |m|
            key = [cls.name, m.name.to_s]
            next unless seen.add?(key)

            queries << { "klass" => cls.name, "canon" => canon, "method" => m.name.to_s }
          end
        end

        base.merge("rule" => "result", "queries" => queries)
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

      def expr_to_json(expr, canon = nil)
        case expr
        when Lit
          { "tag" => "lit", "ty" => expr.ty.to_s }
        when IvarRead
          { "tag" => "ivar_read", "name" => expr.name }
        when IvarWrite
          { "tag" => "ivar_write", "name" => expr.name, "rhs" => expr_to_json(expr.rhs, canon) }
        when Seq
          { "tag" => "seq", "exprs" => expr.exprs.map { |e| expr_to_json(e, canon) } }
        when Branch
          {
            "tag" => "branch",
            "cond" => expr_to_json(expr.cond, canon),
            "then" => expr_to_json(expr.then_branch, canon),
            "else" => expr_to_json(expr.else_branch, canon)
          }
        when Loop
          { "tag" => "loop", "cond" => expr_to_json(expr.cond, canon), "body" => expr_to_json(expr.body, canon) }
        when Call
          {
            "tag" => "call",
            "recv" => expr.recv ? expr_to_json(expr.recv, canon) : nil,
            "name" => expr.name.to_s,
            "args" => expr.args.map { |a| expr_to_json(a, canon) },
            "blk" => expr.blk ? expr_to_json(expr.blk, canon) : nil
          }
        when Ext
          {
            "tag" => "ext",
            "hyps" => expr.hyps.map(&:to_s),
            "recv" => expr.recv ? expr_to_json(expr.recv, canon) : nil,
            "args" => expr.args.map { |a| expr_to_json(a, canon) },
            "blk" => expr.blk ? expr_to_json(expr.blk, canon) : nil
          }
        when Given
          {
            "tag" => "given",
            "site" => expr.site.to_s,
            "ty" => expr.ty.to_s,
            "inner" => expr_to_json(expr.inner, canon)
          }
        when HavocAt
          host = canon ? canon.call(expr.host.to_s) : expr.host.to_s
          { "tag" => "havoc_at", "host" => host, "reason" => expr.reason.to_s }
        when Havoc
          { "tag" => "havoc", "reason" => expr.reason.to_s }
        else
          { "tag" => "havoc", "reason" => "unknown_expr:#{expr.class}" }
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

      # The last segments of every name the program uses where a class or module
      # goes: a class or module it defines or reopens, a superclass, a mixin's host
      # or target, a host-scoped havoc, or a constant alias's target.
      def class_like_tails(program)
        names = program.classes.map(&:name) + program.modules.map(&:name)
        names += program.classes.filter_map(&:superclass)
        names += program.mixins.flat_map { |m| [m.host, m.target] }
        names += program.const_aliases.map(&:target)
        havoc_ats = []
        program.classes.each { |c| (c.methods.map(&:body) + c.body_exprs).each { |e| collect_havoc_ats(e, havoc_ats) } }
        program.modules.each { |m| (m.methods.map(&:body) + m.body_exprs).each { |e| collect_havoc_ats(e, havoc_ats) } }
        program.top_level.each { |e| collect_havoc_ats(e, havoc_ats) }
        names += havoc_ats.map(&:host)
        names.compact.map { |n| tail(n) }.to_set
      end

      def tail(name)
        name.to_s.split("::").last.to_s
      end

      def descendants_of(parents, mixins, target, candidates)
        result = Set[target]
        loop do
          added = false
          candidates.each do |k|
            next if result.include?(k)

            sup = parents[k]
            mods = mixins[k] || []
            if (sup && result.include?(sup)) || mods.any? { |m| result.include?(m) }
              result << k
              added = true
            end
          end
          break unless added
        end
        result.to_a
      end

      def reaches?(hierarchy, reader, writer, seen = Set.new)
        return true if writer == reader
        return false unless seen.add?(writer)

        if hierarchy.modules.include?(writer)
          hosts = hierarchy.hosts.fetch(writer, [])
          return false if hosts.empty?

          return hosts.any? { |h| reaches?(hierarchy, reader, h, seen.dup) }
        end

        Sigfactory::Receivers.shared?(hierarchy, reader, writer)
      end

      def collect_writes(expr, out)
        case expr
        when IvarWrite
          out[expr.name] << expr.rhs
          collect_writes(expr.rhs, out)
        when Seq
          expr.exprs.each { |e| collect_writes(e, out) }
        when Branch
          collect_writes(expr.cond, out)
          collect_writes(expr.then_branch, out)
          collect_writes(expr.else_branch, out)
        when Loop
          collect_writes(expr.cond, out)
          collect_writes(expr.body, out)
        when Given
          collect_writes(expr.inner, out)
        when Call, Ext
          collect_writes(expr.recv, out) if expr.recv
          expr.args.each { |a| collect_writes(a, out) }
          collect_writes(expr.blk, out) if expr.blk
        end
      end

      def collect_havoc_ats(expr, out)
        case expr
        when HavocAt
          out << expr
        when IvarWrite
          collect_havoc_ats(expr.rhs, out)
        when Seq
          expr.exprs.each { |e| collect_havoc_ats(e, out) }
        when Branch
          collect_havoc_ats(expr.cond, out)
          collect_havoc_ats(expr.then_branch, out)
          collect_havoc_ats(expr.else_branch, out)
        when Loop
          collect_havoc_ats(expr.cond, out)
          collect_havoc_ats(expr.body, out)
        when Given
          collect_havoc_ats(expr.inner, out)
        when Call, Ext
          collect_havoc_ats(expr.recv, out) if expr.recv
          expr.args.each { |a| collect_havoc_ats(a, out) }
          collect_havoc_ats(expr.blk, out) if expr.blk
        end
      end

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
