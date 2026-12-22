# frozen_string_literal: true

# The per-method report of Verified RBS Generation (verified-methods.json):
# for each method key, where it was written, which rules gave it, and how
# far its type is checked. It reads what VerifiedGeneration.compare saw
# after the Lean check passed, and its totals must equal that report's two
# denominators, so the per-method view and the published counts never
# disagree. Slot counts live in slots.json; neither file reads the other.
require "json"

module VerifiedMethods
  FORMAT = 1
  STATUSES = %w[verified checked unchecked failed unknown_origin].freeze
  # The theorem that makes a direct key verified, and the checkers whose
  # success on this run's evidence is its premise. A checker name alone
  # proves nothing, so a verified key names both.
  THEOREM = "Withdrawal.Candidates.verified_on"
  CHECKERS = %w[Withdrawal.Candidates.checks Withdrawal.Emission.checkOn Withdrawal.EmissionScope.complete].freeze

  extend self

  # A key as the report writes it: `Owner#name` for an instance method and
  # `Owner.name` for a singleton one. The internal `Owner::<<self#name`
  # comes back with `internal`, so the mapping loses nothing.
  def public_key(key)
    owner, name = key.split("#", 2)
    owner.end_with?("::<<self") ? "#{owner.delete_suffix('::<<self')}.#{name}" : key
  end

  def internal(key)
    return key if key.include?("#")

    owner, name = key.split(".", 2)
    "#{owner}::<<self##{name}"
  end

  def interface_key(key) = key.sub("#", "::_Record#")

  # members: the writer's expanded contract rows; contract_of: a member's
  # contract (name, assumed); seen: compare's detail; report: its counts.
  # origins: the contracts each otherwise unclaimed definition stands on
  # (attribute), and whether that search finished.
  def build(members:, contract_of:, seen:, report:, app:, revision:, app_revision: nil, app_root: nil, fixture: nil, origins: nil)
    by_key = members.group_by(&:method_name)
    all = seen.fetch(:all)
    claimed = {}
    rows = by_key.map do |key, rows_of_key|
      row = contract_row(key, rows_of_key, contract_of, seen, revision)
      claimed[row["emitted_key"]] = key if row["emitted_key"]
      row
    end
    all.each_key do |emitted|
      next if claimed.key?(emitted)

      rows << generated_row(emitted, by_key, contract_of, seen, origins&.fetch(:keys) || {})
    end
    rows.each { |row| row["emitted_key"] &&= public_key(row["emitted_key"]) }
    rows.sort_by! { _1["key"] }
    document = header(app:, revision:, app_revision:, app_root:, fixture:).merge(
      "measured" => true, "failure" => nil,
      "attribution" => origins && { "complete" => origins.fetch(:complete), "runs" => origins.fetch(:runs) },
      "methods" => rows, "totals" => totals(rows)
    )
    reconcile!(document, report)
    document
  end

  # A measurement that did not finish: no list and no totals, never zeros.
  def failed(reason, app:, revision:, app_revision: nil, app_root: nil, fixture: nil)
    header(app:, revision:, app_revision:, app_root:, fixture:).merge("measured" => false, "failure" => reason.to_s)
  end

  def header(app:, revision:, app_revision:, app_root:, fixture:)
    { "format" => FORMAT, "app" => app, "revision" => revision, "app_revision" => app_revision, "app_root" => app_root, "fixture" => fixture }
  end

  def contract_row(key, rows_of_key, contract_of, seen, revision)
    all, where = seen.fetch(:all), seen.fetch(:where)
    interface = interface_key(key)
    emitted = if all.key?(key) then key
              elsif all.key?(interface) then interface
              end
    contracts = rows_of_key.map { contract_of.call(_1) }.uniq
    sources = contracts.map { "contract:#{_1.name}" }
    sources += rows_of_key.filter_map { "registry:#{_1.registry}" if _1.registry }.uniq
    sources << "interface:_Record" if all.key?(interface)
    status, unmet = contract_status(key, seen)
    evidence = if status == "verified"
                 definitions = all.fetch(emitted)
                 raise "Verified key #{key} has #{definitions.size} definitions" unless definitions.size == 1

                 shape = seen.fetch(:registry_shapes, []).include?(key)
                 checkers = shape ? CHECKERS + %w[Withdrawal.RegistryResults.checkOn Withdrawal.RegistryShape.checkAll] : CHECKERS
                 theorem = shape ? "Withdrawal.RegistryShape.verified" : THEOREM
                 if seen.fetch(:record_routes, {}).key?(key)
                   raise "Wrong record target for #{key}" unless seen.fetch(:record_routes).fetch(key) == emitted
                   theorem = "Withdrawal.RecordEmission.verified"
                   checkers = CHECKERS + %w[Withdrawal.RegistryResults.checkOn Withdrawal.RegistryShape.checkAll Withdrawal.RecordEmission.checkOn]
                 end
                 { "theorem" => theorem,
                   "checkers" => checkers, "revision" => revision,
                   "overloads" => definitions.first,
                   "assumptions" => contracts.flat_map { |c| c.assumed.each_index.map { "#{c.name}.assumed.#{_1}" } } }
               end
    { "key" => public_key(key), "emitted_key" => emitted, "output" => emitted && where[emitted],
      "definitions" => emitted ? all.fetch(emitted).size : 0, "sources" => sources, "in_scope" => seen.fetch(:scope).include?(key),
      "status" => status, "unmet" => unmet, "evidence" => evidence }
  end

  # Why a contract key is not verified, as obligations a later proof can
  # meet one by one. Lean checked that a row is not eligible, and that a
  # withdrawn key gets the fallback; no contract type stands on either.
  def contract_status(key, seen)
    if seen.fetch(:covered).include?(key) then ["verified", []]
    elsif seen.fetch(:registry_results, []).include?(key)
      ["checked", %w[argument_shape overload_completeness]]
    elsif !seen.fetch(:initial).include?(key) then ["checked", ["not_eligible"]]
    elsif seen.fetch(:scope).include?(key)
      seen.fetch(:registry).include?(key) ? ["checked", ["registry_correspondence"]] : ["checked", ["interface_correspondence"]]
    elsif !seen.fetch(:survivors).include?(key) then ["checked", ["withdrawn"]]
    else ["unchecked", ["declared_by_app"]]
    end
  end

  # A definition no contract row claims: the interface copy of a contract
  # key that is also written directly, a definition the Writer gives
  # without contracts, or one whose origin this run cannot tell.
  def generated_row(emitted, by_key, contract_of, seen, origins = {})
    direct = emitted.sub("::_Record#", "#")
    owners = emitted == direct ? nil : by_key[direct]
    row = { "key" => public_key(emitted), "emitted_key" => emitted, "output" => seen.fetch(:where)[emitted],
            "definitions" => seen.fetch(:all).fetch(emitted).size, "in_scope" => false, "evidence" => nil }
    if owners
      sources = owners.map { "contract:#{contract_of.call(_1).name}" }.uniq + ["interface:_Record"]
      row.merge("sources" => sources, "status" => "checked", "unmet" => ["interface_correspondence"])
    elsif seen.fetch(:base).key?(emitted)
      row.merge("sources" => ["writer:base"], "status" => "unchecked", "unmet" => ["no_contract"])
    elsif (names = origins[emitted])
      row.merge("sources" => names.sort.map { "contract:#{_1}" }, "status" => "unchecked", "unmet" => ["expansion_correspondence"])
    else
      row.merge("sources" => ["writer:with_contracts"], "status" => "unknown_origin", "unmet" => ["origin"])
    end
  end

  # Which contracts a definition that no typed row claims stands on. A
  # run without a group of contracts that loses or changes the definition
  # says the definition depends on the group; the group is halved until one
  # contract is left. Definitions that every half keeps, though the whole
  # group takes them away, need any one of several contracts and stay
  # unattributed. emit gives the signature files without the named
  # contracts, and parse a file's definitions by key; only the files whose
  # text changed are parsed again, which is most of a run's time.
  # The search stops at the deadline and says it did not finish.
  def attribute(keys, contracts, emit, parse, deadline: nil)
    texts = emit.call([])
    full = parse.call(texts)
    file_of = {}
    texts.each { |file, text| parse.call({ file => text }).each_key { file_of[_1] = file } }
    found = Hash.new { |h, k| h[k] = [] }
    runs = 0
    complete = true
    search = lambda do |group, open|
      next if open.empty?
      if deadline && Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        complete = false
        next
      end

      runs += 1
      files = emit.call(group)
      changed = (texts.keys | files.keys).reject { texts[_1] == files[_1] }
      without = parse.call(files.slice(*changed))
      hit = open.select { changed.include?(file_of[_1]) && without[_1] != full[_1] }
      next if hit.empty?

      if group.size == 1
        hit.each { found[_1] << group.first.name }
      else
        half = group.size / 2
        search.call(group.first(half), hit)
        search.call(group.drop(half), hit)
      end
    end
    search.call(contracts, keys)
    { keys: found.to_h { |k, v| [k, v.uniq] }, complete:, runs: }
  end

  def totals(rows)
    { "generated" => rows.filter_map { _1["emitted_key"] }.uniq.size,
      "contract" => rows.count { _1["in_scope"] },
      "verified" => rows.count { _1["status"] == "verified" },
      "by_status" => STATUSES.to_h { |s| [s, rows.count { _1["status"] == s }] } }
  end

  # The report's denominators and its verified keys are the published ones.
  def reconcile!(document, report)
    totals = document.fetch("totals")
    verified = document.fetch("methods").select { _1["status"] == "verified" }.map { internal(_1["key"]) }.sort
    expected = { "generated" => report.dig(:generated_methods, :total), "contract" => report.dig(:contract_methods, :total),
                 "verified" => report.dig(:contract_methods, :verified) }
    actual = totals.slice(*expected.keys)
    raise "Per-method totals #{actual} differ from the report's #{expected}" unless actual == expected
    raise "Verified keys differ from the report's" unless verified == report.fetch(:verified).sort
  end
end
