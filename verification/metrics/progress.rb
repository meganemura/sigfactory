# frozen_string_literal: true

# The overview uses the same review status as the detailed charts.
# Shop is a fixture. Never substitute its result for an application.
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

  def self.progress(runs, targets)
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
        <nav><strong><img src="./sigfactory.svg" alt="" width="36" height="36">sigfactory</strong><a href="#verified">Coverage</a><a href="#apps">Apps</a><a href="#roadmap">Roadmap</a><a href="#kpis">KPIs</a><a href="#{REPOSITORY}">GitHub</a></nav>
        <img class="hero-mark" src="./sigfactory.svg" alt="" width="256" height="256">
        <h1>Find bugs. Change Ruby safely.</h1>
        <p class="mission">Our goal is to show where Rails code can fail today and which guarantees a change could break. With Verified RBS Generation, sigfactory infers types and checks the reasoning behind them in Lean.</p>
        <a href="#{REPOSITORY}#quick-start">Try sigfactory</a> &nbsp; <a href="#{RESEARCH}">Read the proofs</a> &nbsp; <a href="#finding">See a finding</a>
      </header>
      <div class="aims"><div><strong>Type every method</strong>100% of application methods</div>
      <div><strong>Verify every signature</strong>100% of generated methods</div>
      <div><strong>Earn trust</strong>Zero false findings</div></div>
      <section id="verified" class="overview">
        <p class="eyebrow">Shop · example Rails application</p>
        <h2>How far do the proofs reach?</h2>
        <p>#{stamp}</p><p class="bad">#{notices.join(' ')}</p>
        <div class="scores">#{coverage_number(report, 'generated', 'All generated methods')}
        #{coverage_number(report, 'contracts', 'Contract-derived methods')}</div>
        <p>Both figures count the same methods checked from selection through direct RBS output. The first includes untyped skeletons in its total. The second counts surviving contract methods that need a definition.</p>
        <h3>Contract methods outside direct verification</h3><ul class="gaps">#{list}</ul>
        <p class="note">Registry entries can generate new argument types. Other methods move to an interface. Each method counts once. <a href="#{REPOSITORY}/blob/main/docs/metrics.md#verified-rbs-generation-coverage">How we count</a></p>
        #{coverage_history(rows)}
      </section>
      <section class="overview finding" id="finding">
        <p class="eyebrow">Verified Finding · CodeTriage at b1041cb</p>
        <h2>Why does Ruby never reach File.join?</h2>
        <p>Ruby has to evaluate <code>path</code> before it can call <code>File.join</code>. On a fresh <code>Repo</code> in the Rails test app, Ruby found no method or attribute with that name.</p>
        <div class="finding-example">
          <code>File.join "repos", <mark>path</mark></code>
          <dl>
            <dt>Calling <code>Repo.new.repo_path</code></dt>
            <dd><code>NameError</code> at line 217</dd>
            <dt>Giving the same object a <code>path</code> method that returns <code>"sample"</code></dt>
            <dd><code>"repos/sample"</code></dd>
          </dl>
        </div>
        <p>Lean proves where evaluation stops under the observed lookup conditions. We reproduced the direct call in a test environment. Whether a production request reaches it is unknown.</p>
        <a href="#{REPOSITORY}/blob/main/docs/research/verified-findings.md">Read the evidence and reproduce the finding</a>
      </section>
      <section class="overview" id="proofs"><h2>How verification works</h2>
      <p>Suppose a method gets its return type from another method. If the second definition changes, which types can we still keep?</p>
      <ol class="steps">
      <li><small>Trusted input</small><strong>Observe Rails</strong>Read definitions, method lookup and writes.</li>
      <li><small>Proved in Lean</small><a href="#{RESEARCH}#fourth-result--which-contracts-enter-the-table">Select candidates</a>Check the premises behind each type.</li>
      <li><small>Proved in Lean</small><a href="#{RESEARCH}#second-result--the-full-removal-loop">Withdraw types</a>Keep the largest set whose dependencies still hold.</li>
      <li><small>Checked per run</small><a href="#{RESEARCH}#third-result--from-withdrawal-to-generated-rbs">Read back RBS</a>Match each direct definition and its overloads against the plan.</li>
      </ol>
      <p>Lean proves properties of these checks. We rely on Ruby to collect evidence and parse RBS. The proof does not cover all generator paths or the type checker itself.</p></section>
      #{applications(runs, targets)}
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
      <section id="apps" class="overview"><h2>Real-world applications</h2>
      <p>Latest reviewed run per app. Typed measures the app’s own methods. Verified measures all generated methods. Rename covers names that can change freely.</p>
      <div class="wide"><table class="applications"><thead><tr><th>Application</th>#{labels.map { "<th>#{_1}</th>" }.join}</tr></thead><tbody>#{body.join}</tbody></table></div>
      <p class="note">A dash means no measurement. Pending reviews and recent failures appear in the detailed KPIs.</p>#{history.join}</section>
    HTML
  end
end
