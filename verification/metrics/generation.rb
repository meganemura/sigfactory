# frozen_string_literal: true

module Dashboard
  SOURCES = { "lobsters" => "lobsters/lobsters", "codetriage" => "codetriage/CodeTriage",
              "campfire" => "basecamp/once-campfire", "writebook" => "basecamp/writebook" }.freeze
  APPS = SOURCES.keys.freeze
  COLUMNS = %w[Returns Parameters Ivars Total Calls].freeze

  # What a count of a sample is made of: every place, the ones known by a
  # class or a value, the ones known only by the methods they need, and the
  # results that no caller reads. The sample counts the last among the
  # typed ones; `unread` is nil in a sample from before it was counted
  # apart, and those are then still in `known`.
  Typed = Data.define(:total, :known, :needed, :unread) do
    # Every share of the page is this one, so all of them rise to 100% and
    # none reads as a second count of the same places. A class, an interface
    # and `void` say different things, so each place that shows the share
    # names its parts.
    def all = known + needed + unread.to_i
  end

  def self.typed(count)
    typed, total, needed, unread = count&.values_at("typed", "total", "interface", "void")
    return unless total.is_a?(Integer) && typed.is_a?(Integer) && (typed + needed.to_i).between?(0, total)

    Typed.new(total:, known: typed - unread.to_i, needed: needed.to_i, unread:)
  end

  def self.generation_cell(count)
    found = typed(count) or return "Unavailable"
    return "No slots" if found.total.zero?

    parts = []
    parts << "<span>incl. #{found.needed} by interface only</span>" if found.needed.positive?
    parts << "<span>incl. #{found.unread} <code>void</code></span>" if found.unread.to_i.positive?
    "<strong>#{format('%.2f%%', 100.0 * found.all / found.total)}</strong><span>#{found.all} / #{found.total}</span>#{parts.join}"
  end

  # The patch an app is measured with, and why. Said only from the first
  # sample that has it, since the numbers before it are of the plain app.
  def self.patch_said(samples)
    return "" unless samples.dig("lobsters", "patch")

    "<p class=\"note\">Lobsters is measured with <a href=\"#{patch_url('lobsters', samples.dig('lobsters', 'sha'))}\">one line changed</a>. " \
      "Its task that loads a database dump calls <code>YAML.load_stream</code>, which can build an object of any class with any values inside. " \
      "Because of that one line, every instance variable of the app would stay <code>untyped</code>. " \
      "The patch calls <code>YAML.safe_load_stream</code> with the classes the dump needs. " \
      "sigfactory never assumes what a file holds: <code>sigfactory untyped</code> names such a line, and the types come once the app changes it.</p>"
  end

  def self.patch_url(app, sha) = "#{REPOSITORY}/blob/#{sha.to_s[/\A\h{40}\z/] || 'main'}/verification/targets/#{app}.patch"

  def self.generation_table(samples, setting)
    rows = APPS.map do |app|
      sample = samples[app]
      data = sample&.fetch(setting, nil)
      status = if !sample then "Not measured"
               elsif !data then "Measurement failed"
               elsif data["partial"] then "Partial check"
               else "Measured"
               end
      unless data
        next %(<tr><th scope="row">#{NAMES.fetch(app)}</th><td colspan="5">#{status}</td></tr>)
      end
      cells = %w[results parameters ivars total calls].zip(COLUMNS).map do |key, label|
        %(<td data-label="#{label}">#{generation_cell(data[key])}</td>)
      end
      pin = sample["pin"].to_s[/\A[0-9a-f]{40}\z/]
      source = pin && %(<a href="https://github.com/#{SOURCES.fetch(app)}/commit/#{pin}"><code>#{pin[0, 8]}</code></a>)
      source = "#{source} · <a href=\"#{patch_url(app, sample['sha'])}\">one line patched</a>" if sample["patch"]
      stamp = "<br>#{h(sample['at'])} · #{revision(sample['sha'])}"
      "<tr><th scope=\"row\">#{NAMES.fetch(app)} #{source}<br><small>#{status}#{stamp}</small></th>#{cells.join}</tr>"
    end
    <<~HTML
      <div class="wide"><table class="applications generation"><thead><tr><th>App · revision</th>
      #{COLUMNS.map { "<th>#{_1}</th>" }.join}</tr></thead><tbody>#{rows.join}</tbody></table></div>
    HTML
  end

  # The last whole sample of each app in generation.jsonl. One that was cut
  # off has no "forms", and with it one slow app would take the sum of the
  # four off the page. The apps can stand on different commits, so each
  # place that shows a number names its commit.
  def self.samples(coverage)
    whole = coverage.each_line.reject { _1.strip.empty? }.map { JSON.parse(_1) }.select { _1.key?("forms") }
    whole.to_h { |row| [row["target"], row.except("off", "on").merge("default" => row["off"], "body" => row["on"])] }.slice(*APPS)
  end

  # The share of places with a type, which comes first: the goal is 100%.
  # A card per setting, so the two stand beside each other and neither reads
  # as more rows of the other.
  TYPED_CARDS = {
    "body" => ["Inference on", "<code>Sigfactory.infer_types = true</code>, which is off by default."],
    "forms" => ["Every finished form on", "Inference, and what is finished but still behind a switch, interfaces among them."]
  }.freeze

  # First test run, 2026-12-26. Keep this snapshot separate from generation.jsonl.
  # Each pair counts calls with a known receiver class and all calls, including errors.
  FIRST_TEST_CALLS = {
    "lobsters" => [12_328, 16_678], "codetriage" => [2_084, 2_511],
    "campfire" => [11_499, 14_874], "writebook" => [7_026, 8_383]
  }.freeze

  def self.coverage_pair(known, total)
    return "Not measured" unless total&.positive?

    numbers = [known, total].map { _1.to_s.reverse.scan(/.{1,3}/).join(",").reverse }
    %(<strong>#{format("%.1f%%", 100.0 * known / total)}</strong><small>#{numbers.join(" / ")}</small>)
  end

  # Older reviewed rows may predate the extra "forms" setting. Only the
  # inference-on count is needed here. Never substitute a partial count.
  def self.reviewed_places(history)
    samples = {}
    history.select(&:official?).each do |run|
      run.targets.each do |app, row|
        body = row["on"]
        next unless APPS.include?(app) && body && !body["partial"] && typed(body["total"])&.total&.positive?
        next if samples[app] && samples[app]["at"] >= row.fetch("at")

        samples[app] = row.merge("body" => body)
      end
    end
    samples
  end

  # A test total comes from one reviewed commit with the same settings
  # across all four apps. Do not fill gaps with the first measurement.
  def self.complete_test_calls?(data)
    return false unless data.is_a?(Hash) && data.values_at("check_tests", "infer_types", "check_templates") == [true, false, true]
    return false unless data["unread"] == 0 && !data["incomplete"] && data["files"].is_a?(Integer) && data["files"].positive?

    counts = data.values_at("typed", "interface", "untyped", "error")
    counts.all? { _1.is_a?(Integer) && _1 >= 0 } && counts.sum.positive? && data["total"].is_a?(Integer) && counts.sum == data["total"]
  end

  def self.reviewed_tests(history)
    history.reverse_each.find do |run|
      next unless run.official?

      ids = APPS.map { |app| run.targets.dig(app, "sample_run") }.uniq
      next unless ids.size == 1 && ids.first.is_a?(String) && ids.first.match?(/\A[1-9]\d*\z/)

      APPS.all? { |app| complete_test_calls?(run.targets.dig(app, "test_calls")) }
    end
  end

  def self.test_measurement(run)
    unless run
      return %(<p class="note">First test measurement · 26 December 2026 · <a href="#{REPOSITORY}/commit/b9812881fa58bbc085cb6103404299433e3789a5">b981288</a>. Ruby 4.1.0, scarp 0.4.8, pinned apps without handwritten types. Only <code>check_tests</code> was switched on. Template checks stayed on and inference stayed off.</p>)
    end

    %(<p class="note">Latest reviewed test measurement for all four apps · #{run.at.utc.to_date} UTC · #{revision(run.sigfactory)}. Test and template checks were on. Inference was off.</p>)
  end

  def self.app_and_tests(samples, test_run: nil)
    places = APPS.map do |app|
      body = samples.dig(app, "body")
      typed(body["total"]) if body && !body["partial"]
    end
    calls = APPS.map do |app|
      test_run ? test_run.targets.fetch(app).fetch("test_calls").values_at("typed", "total") : FIRST_TEST_CALLS.fetch(app)
    end
    whole = typed_sum(places) if places.all?
    rows = [nil, *APPS].each_with_index.map do |app, i|
      name = app ? NAMES.fetch(app) : "All four apps"
      found = app ? places[i - 1] : whole
      test = app ? calls[i - 1] : calls.transpose.map(&:sum)
      stamp = samples.dig(app, "at")
      source = %(<small>#{h(stamp[0, 10])} · #{revision(samples[app]["sha"])}</small>) if stamp && found
      value = found ? coverage_pair(found.all, found.total) : "No complete reviewed count"
      %(<tr><th scope="row">#{name}</th><td>#{value}#{source}</td><td>#{coverage_pair(*test)}</td></tr>)
    end
    <<~HTML
      <p>App code counts method results, parameters and instance variables with a derived type. Tests count calls where the checker knows the receiver class. Read each column separately.</p>
      <p class="note">App code uses inference. We have no official count yet for types written by an agent.</p>
      <table class="app-tests">
        <thead><tr><th scope="col">App</th><th scope="col">App code · places</th><th scope="col">Tests · calls</th></tr></thead>
        <tbody>#{rows.join}</tbody>
      </table>
      #{test_measurement(test_run)}
      <details class="topic"><summary>How were these two columns measured?</summary>
      <p>App code shows the latest complete, reviewed count for each app (UTC). We skip partial runs and results awaiting review. The total needs all four apps.</p>
      <p class="note">Tests include examples and setup blocks. In <code>order.save</code>, the receiver is <code>order</code>.</p>
      <p>Test checking is off by default. Our goal is to flag the test lines an app change breaks before you run the suite. We have not measured how well we can do that yet.</p>
      </details>
    HTML
  end

  def self.typed_cards(samples)
    cards = TYPED_CARDS.map do |setting, (title, note)|
      counts = APPS.to_h { |app| [app, typed(samples.dig(app, setting, "total"))] }
      # A sum with an app missing would read as a gain.
      whole = typed_sum(counts.values) unless counts.value?(nil)
      rows = counts.map { |app, found| "<li>#{typed_row(NAMES.fetch(app), found)}</li>" }
      %(<article><h4>#{title}</h4><p class="note">#{note}</p>#{typed_whole(whole)}<ul>#{rows.join}</ul></article>)
    end
    %(<div class="shares">#{cards.join}</div>#{measured_note(samples)})
  end

  def self.measured_note(samples)
    return "" if samples.empty?

    said = samples.map { |app, sample| "#{NAMES.fetch(app)} (#{revision(sample['sha'])})" }
    %(<p class="note">The numbers of each app are from its last whole measurement: #{said.join(", ")}.</p>)
  end

  # One app that did not count `void` apart leaves the sum without it too.
  def self.typed_sum(counts)
    apart = counts.none? { _1.unread.nil? }
    Typed.new(total: counts.sum(&:total), needed: counts.sum(&:needed), unread: apart ? counts.sum(&:unread) : nil,
              known: counts.sum { apart ? _1.known : _1.known + _1.unread.to_i })
  end

  # The four apps together, with what the share is made of.
  def self.typed_whole(found)
    return %(<p class="whole">All four apps <span>Not measured</span></p>) unless found&.total&.positive?

    parts = [["known", "Class or value", found.known], ["needed", "Interface only", found.needed], ["unread", "<code>void</code>", found.unread]]
    keys = parts.map do |part, label, n|
      said = n ? "<strong>#{part_share(n, found)}</strong> #{n}" : "Not counted apart"
      %(<div><dt><i class="#{part}"></i>#{label}</dt><dd>#{said}</dd></div>)
    end
    %(<p class="whole">All four apps <strong>#{part_share(found.all, found)}</strong><span>#{found.all} of #{found.total}</span></p>#{typed_bar(found)}<dl>#{keys.join}</dl>)
  end

  def self.typed_row(name, found)
    return "<span>#{name}</span><small>Not measured</small>" unless found&.total&.positive?

    "<span>#{name}</span><small>#{found.all} of #{found.total}</small><strong>#{part_share(found.all, found)}</strong>#{typed_bar(found)}"
  end

  def self.part_share(count, found) = format("%.1f%%", 100.0 * count / found.total)

  # The bar says each part to a reader who sees no color.
  def self.typed_bar(found)
    parts = { "known" => found.known, "needed" => found.needed, "unread" => found.unread.to_i }
    said = "class or value #{found.known}, interface only #{found.needed}#{", void #{found.unread}" if found.unread}, of #{found.total}"
    %(<div class="track" role="img" aria-label="#{said}" title="#{said}">) +
      parts.map { |part, n| %(<i class="#{part}" style="width:#{part_share(n, found)}"></i>) }.join + "</div>"
  end

  # Said only where a table shows such a count.
  def self.interface_note(samples)
    shown = samples.values.compact.any? do |sample|
      %w[default body interfaces forms].any? { |setting| COLUMNS.any? { sample.dig(setting, _1.downcase.sub("returns", "results"), "interface").to_i.positive? } }
    end
    return "" unless shown

    "<p><strong>By interface only</strong> counts places where no class is known, and the signature names the methods the value needs. The share includes them, and the count beside it says how many they are.</p>"
  end

  def self.generate(samples, preliminary, history = [])
    environment = APPS.filter_map do |app|
      versions = samples.dig(app, "versions")
      next unless versions

      names = %w[ruby rails rbs scarp steep].filter_map { |name| "#{name} #{h(versions[name])}" if versions[name] }
      # The off and on tables run as a user does. Only "forms" has these.
      flags = samples.dig(app, "scarp_flags") || []
      names << "every form on: scarp #{h(flags.join(' '))}" unless flags.empty?
      { "init" => ["init_cost"], "frozen stats" => ["default", "stats_cost"],
        "frozen stats with bodies" => ["body", "stats_cost"] }.each do |label, path|
        cost = samples.dig(app, *path)
        next unless cost && cost["seconds"].is_a?(Numeric) && cost["peak_kib"].is_a?(Integer)

        names << "#{label} #{cost['seconds']} s / #{(cost['peak_kib'] / 1024.0).round(1)} MiB peak RSS"
      end
      "<li#{AS_IS}>#{NAMES.fetch(app)} · #{names.join(' · ')}</li>"
    end
    <<~HTML
      <section class="overview" id="generate">
        <h2>Start with the Rails app you have</h2>
        <p>Use Ruby 4.0+ and Steep 2.2. Add the gem to your Gemfile, then run the commands from the app root. The first check boots Rails.</p>
        <div class="snippets">
          <article><h3>Gemfile</h3><pre>group :development do
        gem "sigfactory", require: false
      end</pre></article>
          <article><h3>Terminal</h3><pre>bundle install
      bundle exec sigfactory init</pre></article>
        </div>
        <p>Start without handwritten types. Review each warning. The checker can miss mistakes and flag valid code. Test checks are off by default.</p>
        <a href="#{REPOSITORY}#quick-start">Full setup guide</a>
        <details class="topic"><summary>Why can the last order be missing?</summary>
        <h3>From a Rails association to a method check</h3>
        <p>In Shop, <code>Customer</code> has at most one last order. The <code>?</code> in the generated signature means the result can be an order or <code>nil</code>.</p>
        <div class="snippets">
          <article><h3>Ruby · Customer</h3><pre>has_one :last_order,
        -&gt; { order(placed_at: :desc) },
        class_name: "Order"</pre></article>
          <article><h3>Generated RBS</h3><pre>%a{pure} def last_order: () -&gt; ::Order?</pre>
          <h3>Type check</h3><pre>customer = Customer.first!
      customer.last_order<mark>.total</mark></pre></article>
        </div>
        <p>Here is the finding for this call from <code>bundle exec sigfactory check</code>. Calls on an <code>untyped</code> value are not checked.</p>
        <pre>app/services/receipt.rb:4:24: [error]
      Type `(::Order | nil)` does not have method `total`</pre>
        <p>Where evidence runs out, signatures keep <code>untyped</code>. Reaching 100% is a long-term research goal.</p>
        <a href="#{REPOSITORY}/tree/main/test/fixture/shop">Explore Shop</a>
        </details>
        <h2>What if an agent writes the type?</h2>
        <p>An agent gives a gift message the type <code>String</code>. A caller can still pass the number <code>42</code>. Check the value where it enters the app so you no longer have to trust every caller.</p>
        <a href="./learn/a-promise.html">Find the call and check the value →</a>
        <details class="topic"><summary>Check a batch of types with a coding agent</summary>
        <p>Save the generated signatures. From the app root, run the matching sigfactory checkout’s <code>bin/check-hand</code> before editing. Have the agent draft related types in <code>sig/hand/</code>. Compare diagnostics using the same saved signatures.</p>
        <p>A clean comparison can miss mistakes. Regenerate with <code>rbs</code> after the batch, run <code>check</code> and inspect <code>assumed --leaks</code>. Fix unsupported types and rerun the checks and tests.</p>
        <p>Allow time for full regeneration on large apps. The official measurements do not time <code>rbs</code> separately. The time for <code>init</code> includes the first check.</p>
        <a href="#{REPOSITORY}/blob/main/docs/typing-a-rails-app.md">Follow the agent guide</a>
        </details>
        <p><a href="./learn/">Learn it in short chats</a> (<a href="./learn/ja/" lang="ja" hreflang="ja">日本語</a>)</p>
      </section>
      <section class="overview" id="generation">
        <h2>How much can sigfactory derive on real Rails apps?</h2>
        #{app_and_tests(reviewed_places(history), test_run: reviewed_tests(history))}
        <details class="topic"><summary>Compare default settings with inference and see the history</summary>
        <h3>Latest generation samples</h3>
        <p>Default <code>init</code> on four pinned Rails apps in the test environment, without handwritten RBS or a collection. Each measured row shows the app revision, UTC measurement time and sigfactory commit.</p>
        #{'<p class="bad">Preliminary measurements · review pending</p>' if preliminary}
        <h3 id="typed">Places with a type</h3>
        <p><strong>Higher is better, and the goal is 100%.</strong> A place is a method's result, a parameter, or an instance variable of the app. In the empty part of each bar the signature still says <code>untyped</code>.</p>
        #{typed_cards(samples)}
        #{patch_said(samples)}
        <p class="note">Class or value also counts a parameter shown to take any value (<code>top</code>). An interface names only the methods a value needs. <code>void</code> says that no caller reads the result.</p>
        <h3 id="defaults">With the defaults</h3>
        #{generation_table(samples, "default")}
        <p>We count application declarations in every folder <code>init</code> checks: <code>app/</code>, <code>lib/</code> and the other folders the app autoloads. Total combines method returns, parameter positions and instance variables written directly in instance methods. Each cell shows typed / eligible, and under it how many of the typed ones are by interface only or <code>void</code>.</p>
        <p><strong>Calls count separately.</strong> Call coverage divides typed calls by all typed, untyped and error calls. A partial check may miss calls. Rails can type a query even when your own method has an unknown return type.</p>
        #{%(<details class="trend"><summary>Runtime and gem versions</summary><p>Single CI runs on Linux. Wall time includes Bundler startup. Peak RSS is the largest resident set reported by GNU time across processes, without adding concurrent workers.</p><ul>#{environment.join}</ul></details>) unless environment.empty?}
        <details class="trend"><summary>Experiment · infer types from method bodies</summary>
        <p>The same applications with <code>Sigfactory.infer_types = true</code>. These measurements stay separate from the defaults. When calls leave the class of a parameter unknown, sigfactory can sometimes write an RBS interface listing methods the body always calls on it. <a href="./learn/what-it-needs.html">A short chat</a> shows one (<a href="./learn/ja/what-it-needs.html" lang="ja">日本語</a>).</p>
        #{generation_table(samples, "body")}</details>
        #{interface_note(samples)}
        #{coverage(history)}
        <p>Default skeletons preserve method shapes. To fill in parameters we need evidence about callers. Dynamic dispatch can hide those callers, and a later write can invalidate a field type. Tracking these dependencies is an open research problem.</p>
        <a href="#{REPOSITORY}/blob/main/docs/research/2026-12/21-pages.md">Counting rules and limitations</a> ·
        <a href="#{REPOSITORY}/actions/workflows/samples.yml">Measurement runs</a>
        </details>
      </section>
    HTML
  end
end
