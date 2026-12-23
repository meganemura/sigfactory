# frozen_string_literal: true

module Dashboard
  SOURCES = { "lobsters" => "lobsters/lobsters", "codetriage" => "codetriage/CodeTriage",
              "campfire" => "basecamp/once-campfire", "writebook" => "basecamp/writebook" }.freeze
  APPS = SOURCES.keys.freeze
  COLUMNS = %w[Returns Parameters Ivars Total Calls].freeze

  def self.generation_cell(count)
    typed, total = count&.values_at("typed", "total")
    return "Unavailable" unless total.is_a?(Integer) && typed.is_a?(Integer) && typed.between?(0, total)
    return "No slots" if total.zero?

    # Never added to the share: these have no class, only the methods the
    # app's code asks of them.
    needed = count["interface"].to_i
    more = needed.positive? ? "<span>+ #{needed} by interface only</span>" : ""
    # The sample counts them among the typed ones, and a result that no
    # caller reads has no class either.
    unread = count["void"].to_i
    typed -= unread
    more += "<span>+ #{unread} <code>void</code></span>" if unread.positive?
    "<strong>#{format('%.2f%%', 100.0 * typed / total)}</strong><span>#{typed} / #{total}</span>#{more}"
  end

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
      stamp = "<br>#{h(sample['at'])} · #{revision(sample['sha'])}"
      "<tr><th scope=\"row\">#{NAMES.fetch(app)} #{source}<br><small>#{status}#{stamp}</small></th>#{cells.join}</tr>"
    end
    <<~HTML
      <div class="wide"><table class="applications generation"><thead><tr><th>App · revision</th>
      #{COLUMNS.map { "<th>#{_1}</th>" }.join}</tr></thead><tbody>#{rows.join}</tbody></table></div>
    HTML
  end

  # The places with no type, which come first: the goal is none. What has
  # one is told apart, since a class, the methods a value needs, and
  # `void` do not say the same.
  UNTYPED_ROWS = { "body" => "Inference on", "forms" => "Inference and every finished form on" }.freeze

  def self.left_table(samples)
    rows = UNTYPED_ROWS.flat_map do |setting, label|
      counts = APPS.to_h { |app| [app, left_counts(samples.dig(app, setting, "total"))] }
      # A sum with an app missing would read as a gain.
      whole = counts.values.compact.then { |all| all.size == APPS.size ? all.transpose.map { |column| column.include?(nil) ? nil : column.sum } : nil }
      [["All four apps", whole], *APPS.map { [NAMES.fetch(_1), counts[_1]] }].each_with_index.map do |(name, found), index|
        head = index.zero? ? %(<tr class="setting"><th scope="rowgroup" colspan="5">#{label}</th></tr>) : ""
        "#{head}<tr><th scope=\"row\">#{name}</th>#{left_cells(found)}</tr>"
      end
    end
    <<~HTML
      <div class="wide"><table class="applications generation left"><thead><tr><th>App</th><th>Untyped</th><th>Class or value</th><th>Interface only</th><th><code>void</code></th></tr></thead>
      <tbody>#{rows.join}</tbody></table></div>
    HTML
  end

  # [total, typed, interface, void]; void is nil in a sample from before it
  # was counted, and is then still among the typed ones.
  def self.left_counts(count)
    typed, total = count&.values_at("typed", "total")
    return unless typed.is_a?(Integer) && total.is_a?(Integer) && total.positive?

    [total, typed, count["interface"].to_i, count["void"]]
  end

  def self.left_cells(found)
    return %(<td colspan="4">Not measured</td>) unless found

    total, typed, needed, void = found
    share = ->(n) { format("%.1f%%", 100.0 * n / total) }
    cell = ->(label, n) { %(<td data-label="#{label}">#{n}<span>#{share.(n)}</span></td>) }
    left = total - typed - needed
    %(<td data-label="Untyped"><strong>#{left} of #{total}</strong><span>#{share.(left)}</span></td>) +
      cell.("Class or value", typed - void.to_i) + cell.("Interface only", needed) +
      (void ? cell.("void", void) : %(<td data-label="void">Not counted</td>))
  end

  # Said only where a table shows such a count.
  def self.interface_note(samples)
    shown = samples.values.compact.any? do |sample|
      %w[default body interfaces forms].any? { |setting| COLUMNS.any? { sample.dig(setting, _1.downcase.sub("returns", "results"), "interface").to_i.positive? } }
    end
    return "" unless shown

    "<p><strong>By interface only</strong> counts places where no class is known, and the signature names the methods the value needs. The share does not include them.</p>"
  end

  def self.generate(samples, preliminary, history = [])
    environment = APPS.filter_map do |app|
      versions = samples.dig(app, "versions")
      next unless versions

      names = %w[ruby rails rbs scarp steep].filter_map { |name| "#{name} #{h(versions[name])}" if versions[name] }
      { "init" => ["init_cost"], "frozen stats" => ["default", "stats_cost"],
        "frozen stats with bodies" => ["body", "stats_cost"] }.each do |label, path|
        cost = samples.dig(app, *path)
        next unless cost && cost["seconds"].is_a?(Numeric) && cost["peak_kib"].is_a?(Integer)

        names << "#{label} #{cost['seconds']} s / #{(cost['peak_kib'] / 1024.0).round(1)} MiB peak RSS"
      end
      "<li>#{NAMES.fetch(app)} · #{names.join(' · ')}</li>"
    end
    <<~HTML
      <section class="overview" id="generate">
        <p class="eyebrow">01 / Generate</p>
        <h2>Start with the Rails app you have</h2>
        <p>Use Ruby 3.4+ and a working development database. Add the gem, then let Rails boot for the first check.</p>
        <div class="snippets">
          <article><h3>Gemfile</h3><pre>group :development do
        gem "sigfactory", require: false
      end</pre></article>
          <article><h3>Terminal</h3><pre>bundle install
      bundle exec sigfactory init</pre></article>
        </div>
        <h3>From a Rails enum to a caught typo</h3>
        <p>In the sample shop, Order declares three possible states. The generated reader also allows nil, and <code>%a{pure}</code> says that a call changes nothing, so a nil check holds for the next call. Try a misspelled column in a query and run <code>bundle exec sigfactory check</code>.</p>
        <div class="snippets">
          <article><h3>Ruby · Order</h3><pre>enum :status, {
        pending: "pending",
        paid: "paid",
        shipped: "shipped"
      }, default: "pending"</pre></article>
          <article><h3>Generated RBS</h3><pre>%a{pure} def status: () -&gt; ("pending" | "paid" | "shipped")?</pre>
          <h3>Type check</h3><pre>Order.where(customer: @customer, <mark>staus</mark>: %w[paid shipped])</pre>
          Order has no column staus. Did you mean <strong>status</strong>?</article>
        </div>
        <p>Where evidence runs out, signatures keep <code>untyped</code>. Reaching 100% is a long-term research goal.</p>
        <a href="#{REPOSITORY}#quick-start">Full setup guide</a> · <a href="#{REPOSITORY}/tree/main/test/fixture/shop">Explore Shop</a>
      </section>
      <section class="overview" id="generation">
        <h2>How much of my app gets typed?</h2>
        <p>Default <code>init</code> on four pinned Rails apps in the test environment, without handwritten RBS or a collection. Each measured row shows the app revision, UTC measurement time and sigfactory commit.</p>
        #{'<p class="bad">Preliminary measurements · review pending</p>' if preliminary}
        <h3 id="untyped">Places still untyped</h3>
        <p>The first goal is none. A place is a method's result, a parameter, or an instance variable of the app. These rows have <code>Sigfactory.infer_types = true</code>, which is off by default. An interface names only the methods a value needs, and <code>void</code> says that no caller reads the result, so each has a column of its own. The second group also turns on every finished form that is still behind a switch, interfaces among them.</p>
        #{left_table(samples)}
        <h3>With the defaults</h3>
        #{generation_table(samples, "default")}
        <p>We count application declarations in every folder <code>init</code> checks: <code>app/</code>, <code>lib/</code> and the other folders the app autoloads. Total combines method returns, parameter positions and instance variables written directly in instance methods. Each cell shows typed / eligible. A result written <code>void</code>, which no caller reads, stands beside the share and is not in it.</p>
        <p><strong>Calls count separately.</strong> Call coverage divides typed calls by all typed, untyped and error calls. A partial check may miss calls. Rails can type a query even when your own method has an unknown return type.</p>
        #{%(<details class="trend"><summary>Runtime and gem versions</summary><p>Single CI runs on Linux. Wall time includes Bundler startup. Peak RSS is the largest resident set reported by GNU time across processes, without adding concurrent workers.</p><ul>#{environment.join}</ul></details>) unless environment.empty?}
        <details class="trend"><summary>Experiment · infer types from method bodies</summary>
        <p>The same applications with <code>Sigfactory.infer_types = true</code>. These measurements stay separate from the defaults.</p>
        #{generation_table(samples, "body")}</details>
        <details class="trend" open><summary>Experiment · add interfaces for parameters</summary>
        <p>The same again with <code>SIGFACTORY_INTERFACES=1</code>, which is off unless you set it. A parameter whose class no call settles gets an RBS interface: the methods that every run of its method's body calls on it. <a href="./learn/what-it-needs.html">A short chat</a> shows one (<a href="./learn/ja/what-it-needs.html" lang="ja">日本語</a>).</p>
        #{generation_table(samples, "interfaces")}</details>
        #{interface_note(samples)}
        #{coverage(history)}
        <p>Default skeletons preserve method shapes. To fill in parameters we need evidence about callers. Dynamic dispatch can hide those callers, and a later write can invalidate a field type. Tracking these dependencies is an open research problem.</p>
        <a href="#{REPOSITORY}/blob/main/docs/research/2026-12/21-pages.md">Counting rules and limitations</a> ·
        <a href="#{REPOSITORY}/actions/workflows/pages.yml">Measurement runs</a>
      </section>
    HTML
  end
end
