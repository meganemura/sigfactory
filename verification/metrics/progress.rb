# frozen_string_literal: true

# The overview uses the same review status as the detailed charts.
# Shop is a fixture. Never substitute its result for an application.
require_relative "generation"

module Dashboard
  RESEARCH = "#{REPOSITORY}/blob/main/docs/verified-rbs-generation.md"
  SHOP_REFERENCE = JSON.parse(File.read(File.join(__dir__, "shop_reference.json"))).freeze

  def self.coverage_rows(runs, target)
    runs.filter_map do |run|
      shop = target == "shop"
      row = run.targets[shop ? "codetriage" : target] or next
      report = row.dig("kpi", shop ? "shop_rbs" : "verified_rbs") or next
      [run, report]
    end
  end

  def self.percent(report, denominator)
    total = report[denominator]
    return unless report["status"] == "checked" && total&.positive?

    format("%.2f%%", 100.0 * report.fetch("verified") / total)
  end

  def self.shop_badge(runs)
    pair = coverage_rows(runs, "shop").reverse.find { |run, _| run.official? }
    badge(pair ? "shop verified / generated" : "shop baseline / generated",
          percent(pair ? pair.last : SHOP_REFERENCE, "generated"), "teal")
  end

  def self.revision(sha)
    return "unknown revision" unless sha&.match?(/\A[0-9a-f]{7,40}\z/)

    %(<a href="#{REPOSITORY}/commit/#{sha}"><code>#{sha[0, 8]}</code></a>)
  end

  def self.coverage_number(report, denominator, label)
    value = percent(report, denominator)
    counts = value ? "#{report['verified']} of #{report[denominator]}" : "No eligible methods"
    <<~HTML
      <div class="fraction"><span>#{label}</span><strong>#{value || "—"}</strong>
      <div class="track"><i style="width:#{value || '0%'}"></i></div>#{counts}</div>
    HTML
  end

  def self.coverage_history(rows)
    return "<p class=\"note\">Scheduled measurements will appear here after the next CodeTriage run.</p>" if rows.empty?

    history = rows.last(30).reverse.map do |run, report|
      values = %w[generated contracts].map do |key|
        value = percent(report, key)
        label = report["status"] == "checked" ? "No methods" : "Check failed"
        value ? %(<td>#{value} · #{report['verified']} / #{report[key]}<div class="track"><i style="width:#{value}"></i></div></td>) : "<td>#{label}</td>"
      end
      "<tr><td>#{day(run.at)}#{' · preliminary' unless run.official?}</td><td>#{revision(run.sigfactory)}</td>#{values.join}</tr>"
    end
    <<~HTML
      <details class="trend"><summary>Measurement history · latest #{history.size} runs</summary>
      <div class="wide"><table><thead><tr><th>Run</th><th>Commit</th><th>All generated</th><th>Contract methods</th></tr></thead>
      <tbody>#{history.join}</tbody></table></div></details>
    HTML
  end

  DEMO = File.read(File.join(__dir__, "behavior.html")).freeze

  def self.navigation(home: "./", icon: "./sigfactory.svg", learn: "./learn/")
    prefix = home == "./" ? "" : home
    %(<nav class="site-nav"><strong><a href="#{home}"><img src="#{icon}" alt="" width="36" height="36">sigfactory</a></strong><a href="#{prefix}#generate">Install</a><a href="#{prefix}#generation">Coverage</a><a href="#{learn}">Learn</a><a href="#{REPOSITORY}">GitHub</a>#{switch("en")}</nav>)
  end

  def self.progress(runs, targets, samples: {}, history: [], preliminary: false)
    rows = coverage_rows(runs, "shop")
    run, report = rows.reverse.find { |r, data| r.official? && data["status"] == "checked" }
    report ||= SHOP_REFERENCE
    stamp = run ? "Last successful reviewed run · #{day(run.at)} · #{revision(run.sigfactory)}" :
                  "Reference measurement · #{SHOP_REFERENCE.fetch('date')} · #{revision(SHOP_REFERENCE.fetch('commit'))}"
    latest, data = rows.last
    notices = []
    notices << "Latest check failed. Showing the previous result." if data && data["status"] != "checked"
    notices << "Latest run awaits review. See history." if latest && !latest.official?
    gaps = { "Registry-built overloads" => report["registry"], "Record interfaces only" => report["interface"] }
    list = gaps.sort_by { |_, count| -count }.map { |name, count| "<li>#{name} <strong>#{count}</strong></li>" }.join
    <<~HTML
      <header class="intro">
        #{navigation}
        <img class="hero-mark" src="./sigfactory.svg" alt="" width="256" height="256">
        <h1>More types. <span>Fewer assumptions.</span></h1>
        <p class="mission">Can you call this method on that value? sigfactory writes type signatures (RBS) from your Rails app and checks calls before you run the code.</p>
        <div class="example">
          <pre>customer.last_order<mark>.total</mark></pre>
          <p>In Shop, <code>last_order</code> returns <code>nil</code> for a customer with no orders. <code>sigfactory check</code> uses Steep to flag the call to <code>total</code> on a possible <code>nil</code>.</p>
          <pre>customer.last_order<code class="correct">&amp;.</code>total</pre>
          <p>With <code>&amp;.</code>, no order means no amount (<code>nil</code>).</p>
        </div>
        <div class="actions">
          <a href="./learn/the-typo.html">Follow the call in Shop →</a>
          <a href="#generate">Install in your Rails app ↓</a>
        </div>
      </header>
      #{generate(samples, preliminary, history)}
      <h2 class="explore">Explore the evidence</h2>
      <details class="topic"><summary>Which rules have proofs? What do tests cover?</summary>
      <section id="research" class="overview">
        <p class="eyebrow">Research today</p>
        <h2>Why trust generated types?</h2>
        <a href="#finding">Verified Findings</a> · <a href="#changes">Verified Changes</a>
        <p>sigfactory generates RBS for Rails and uses Lean to check specific claims about types, failures and edits. Each claim depends on evidence from a particular version of the code.</p>
        <div class="research-lines">
          <article><h3>Verified RBS Generation</h3>
          <p>Why trust a signature? Lean checks which contract types survive when dependencies disappear. We compare the plan with generated RBS, including supported overloads and record interfaces.</p>
          <a href="#verified">See measured coverage</a> · <a href="#proofs">Proof steps</a></article>
          <article id="finding"><h3>Verified Findings</h3>
          <p>Where does evaluation stop? In a modeled call like <code>format(missing_name)</code>, Ruby must evaluate the argument first. If lookup fails there, the formatter never runs.</p>
          <p>This depends on the observed lookup order and execution path. Production reachability is a separate question.</p>
          <a href="#{REPOSITORY}/tree/main/verification/experiments/method_ast">Explore the models</a></article>
          <article id="changes"><h3>Verified Changes</h3>
          <p>Can a rewrite preserve the returned text? For selected substitutions, Lean checks the result under assumptions about ownership, dispatch and encoding.</p>
          <p>A shared string or a different method definition can invalidate the proof. Equal text alone says nothing about other effects.</p>
          <a href="#{REPOSITORY}/blob/main/verification/experiments/method_ast/Substitution.lean">Read the theorem</a></article>
        </div>
      </section>
      <section id="verified" class="overview">
        <p class="eyebrow">Shop · sample Rails app · proof coverage only</p>
        <h2>How far do the proofs reach?</h2>
        <p>#{stamp}</p><p class="bad">#{notices.join(' ')}</p>
        <div class="scores">#{coverage_number(report, 'generated', 'All generated methods')}
        #{coverage_number(report, 'contracts', 'Contract-derived methods')}</div>
        <p>Both figures count the same methods checked from selection through supported RBS output. The first includes untyped skeletons in its total. The second counts surviving contract methods that need a definition.</p>
        <h3>Remaining contract verification gaps</h3><ul class="gaps">#{list}</ul>
        <p class="note">Registry entries can generate new argument types. Other methods move to an interface. Each method counts once. <a href="#{REPOSITORY}/blob/main/docs/metrics.md#verified-rbs-generation-coverage">How we count</a></p>
        #{coverage_history(rows)}
      </section>
      <section class="overview" id="proofs"><h2>How verification works</h2>
      <p>Suppose a method gets its return type from another method. If the second definition changes, which types can we still keep?</p>
      <ol class="steps">
      <li><small>Trusted input</small><strong>Observe Rails</strong>Read definitions, method lookup and writes.</li>
      <li><small>Rule proved in Lean</small><a href="#{RESEARCH}#fourth-result--which-contracts-enter-the-table">Select candidates</a>Check the premises behind each type.</li>
      <li><small>Rule proved in Lean</small><a href="#{RESEARCH}#second-result--the-full-removal-loop">Withdraw types</a>Keep the largest set whose dependencies still hold.</li>
      <li><small>Checked per run</small><a href="#{RESEARCH}#third-result--from-withdrawal-to-generated-rbs">Read back RBS</a>Match supported definitions and overloads against the plan.</li>
      </ol>
      <p>We rely on Ruby to collect evidence and parse RBS. The proof does not cover all generator paths or the type checker itself.</p>
      <h3 id="derived">Derived is not proved</h3>
      <p>A <strong>derived</strong> type is one that sigfactory works out from code and facts about the app. Two kinds of evidence support those rules, and they do not promise the same.</p>
      <div class="research-lines two">
        <article><h4>Proved in Lean</h4>
        <p>Rules that choose contract types, withdraw them and check the written RBS, and the types of many contracts.</p>
        <p><strong>What it shows:</strong> the statement holds in every case the Lean model covers, not only in the cases we tried.</p>
        <p><strong>What it leaves open:</strong> the proof is about the model. It does not show that the running Ruby code does the same. Tests and comparisons with real runs check that.</p></article>
        <article><h4>Tested with counterexamples</h4>
        <p>Most rules that derive types from your app’s own code. We write Ruby programs meant to break a rule, run them, and compare each value with its type. We fix the holes we find, or record them as known.</p>
        <p><strong>What it shows:</strong> the rule held in the programs we tried, except for the known holes.</p>
        <p><strong>What it leaves open:</strong> a case nobody has thought of can still break the rule.</p></article>
      </div>
      <p class="note">Contract types with no proof rest on a comparison with real runs of the library. The shares of typed places do not yet say which kind of evidence each type has. <a href="#{REPOSITORY}/tree/main/test/probes">See the counterexamples</a></p></section>
      </details>
      <details class="topic"><summary>Preview a change review in a simulation</summary>
      <section class="overview"><p class="eyebrow">Verified Ruby Development</p>
      <h2>Review behavior, not code.</h2>
      <p>This simulation lets you hide edits marked as preserving behavior. It does not verify your pull request.</p></section>
      #{DEMO}
      <section class="overview" id="vision">
        <p class="eyebrow">Future work · No automated merge decisions today</p>
        <h2>What still needs a human?</h2>
        <p><strong>Behavioral Diff</strong> would compare what callers observe before and after a change, including return values, exceptions, writes and external events. Reviewers could inspect the smallest remaining set of decisions, reopen any proof and see what is still unknown.</p>
        <p><strong>Verified Merge</strong> would allow automatic merging only when the combined patch preserves every behavior required by repository policy against the current base. A changed outcome needs a decision. Missing evidence keeps the change in review.</p>
        <a href="#{REPOSITORY}/blob/main/docs/research/behavioral-review.md">Read the research plan</a> · <a href="#apps">Apps</a> · <a href="#kpis">Detailed KPIs</a>
      </section>
      </details>
      <details class="topic"><summary>Compare types, proofs and renames across apps</summary>
      #{applications(runs, targets)}
      </details>
    HTML
  end

  def self.applications(runs, targets)
    labels = ["Typed", "Verified", "Rename", "False findings", "Run"]
    body = (targets | TARGETS | ["fizzy"]).map do |target|
      run = runs.reverse.find { _1.official? && _1.targets.key?(target) }
      record = run&.targets&.fetch(target)
      kpi = record && record["status"].to_i.zero? ? record["kpi"] || {} : {}
      typed = ratio("types", "methods_typed", "methods").call(kpi).first
      rename = kpi.dig("rename", "share_of_free")
      coverage = kpi["verified_rbs"] || {}
      checked = percent(coverage, "generated")
      verified = checked ? "#{checked} (#{coverage['verified']}/#{coverage['generated']})" : (coverage["status"] == "failed" ? "Check failed" : "Not measured")
      status = if !run then "Not measured"
               elsif !record["status"].to_i.zero? then "Run failed"
               else day(run.at)
               end
      cells = [typed && say(typed, :share), verified, rename && say(rename, :share), kpi.dig("everything_on", "check_false"), status]
      "<tr><th scope=\"row\">#{h(NAMES.fetch(target, target))}</th>#{labels.zip(cells).map { |label, v| %(<td data-label="#{label}">#{h(v || '—')}</td>) }.join}</tr>"
    end
    history = targets.filter_map do |target|
      rows = coverage_rows(runs, target)
      next if rows.empty?

      "<h3>#{h(NAMES.fetch(target, target))}</h3>#{coverage_history(rows)}"
    end
    <<~HTML
      <section id="apps" class="overview"><h2>Research benchmarks</h2>
      <p>Separate research settings. Latest reviewed run per app. Typed measures the app’s own methods. Verified measures all generated methods. Rename covers names that can change freely.</p>
      <div class="wide"><table class="applications"><thead><tr><th>Application</th>#{labels.map { "<th>#{_1}</th>" }.join}</tr></thead><tbody>#{body.join}</tbody></table></div>
      <p class="note">A dash means no measurement. Pending reviews and recent failures appear in the detailed KPIs.</p>#{history.join}</section>
    HTML
  end
end
