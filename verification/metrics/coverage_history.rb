# frozen_string_literal: true

# The page's typed shares over time, with inference from method bodies off
# and on: the lines keep_samples.rb writes in, two small charts per app
# out. Each line of a chart is named by its setting, never "default", so a
# change of the default moves no line.
#
# The counts are those of the tables above the charts, whose inventory is
# wider than the type slots of kpi.jsonl. The two are never joined.
module Dashboard
  ON = "Inference on"
  OFF = "Inference off"
  SETTINGS = { ON => "on", OFF => "off" }.freeze

  Coverage = Data.define(:id, :title, :key, :what)
  COVERAGE = [
    Coverage.new(id: "slots", title: "Places with a type", key: "total",
                 what: "Method returns, parameters and instance variables with a type, as a share of all of them. Higher is better, and the goal is 100%."),
    Coverage.new(id: "calls", title: "Typed calls", key: "calls",
                 what: "Calls the checker can check, as a share of all calls. Rails models give most of these types, so the share is high with inference off too.")
  ].freeze

  # One run per sigfactory commit, with each app's line in place of the
  # KPIs, at the time its first app was sampled.
  def self.coverage_runs(text)
    rows = text.each_line.reject { _1.strip.empty? }.map { JSON.parse(_1) }
    runs = rows.group_by { _1.fetch("sha") }.map do |sha, lines|
      Run.new(name: sha, at: lines.map { Time.iso8601(_1.fetch("at")) }.min, sigfactory: sha, targets: lines.to_h { [_1.fetch("target"), _1] })
    end
    runs.sort_by(&:at)
  end

  # A commit that another app was sampled at and this one was not has a
  # point with no value, which breaks the line there.
  def self.coverage_points(runs, app, setting, key)
    first = runs.index { _1.targets.key?(app) } or return []
    runs.drop(first).map do |run|
      found = typed(run.targets.dig(app, setting, key))
      next Point.new(run:, value: nil, reason: "no sample at this commit", failed: false) unless found&.total&.positive?

      Point.new(run:, value: found.all.to_f / found.total, reason: nil, failed: false, counts: [found.all, found.total])
    end
  end

  # The runs where the app, its patch, or the files counted are not those of the run
  # before. The share can move there with no change in what is typed.
  def self.recounted(runs, app)
    sampled = runs.select { _1.targets.key?(app) }
    sampled.each_cons(2).select { |a, b| %w[pin patch files].any? { a.targets[app][_1] != b.targets[app][_1] } }
  end

  def self.coverage_figure(runs, app, coverage)
    lines = SETTINGS.to_h { |name, setting| [name, coverage_points(runs, app, setting, coverage.key)] }
    # The app keeps the color it has on every chart of the page, for the
    # line with inference on. The line with it off is in the text's color.
    names = TARGETS.map { _1 == app ? ON : _1 }
    chart = chart("coverage-#{coverage.id}-#{app}", "#{NAMES.fetch(app)}: #{coverage.title.downcase}", coverage.what, value: nil, format: :share)
    changes = recounted(runs, app)
    "<figure id=\"#{chart.id}\"><figcaption><strong>#{h(chart.title)}</strong></figcaption>" \
      "#{svg(runs, names, chart, lines, marks: changes.map(&:last))}#{coverage_table(names, lines)}" \
      "#{changes.map { |before, after| recount_note(app, before, after) }.join}</figure>"
  end

  def self.coverage_table(names, lines)
    rows = lines.map do |name, points|
      # The newest official value. When a later commit has none, it says
      # its time, so it does not read as today's.
      point = points.reverse.find { _1.value && _1.run.official? }
      early = preliminary(points)
      old = point && point != current(points) ? " <span class=\"dim\">(#{day(point.run.at)})</span>" : ""
      cell = if point then "<td class=\"num\">#{say(point.value, :share)}#{old}#{coverage_early(early)}</td><td class=\"num\">#{point.counts.join(' of ')}</td>"
             else "<td class=\"num why\" colspan=\"2\">not measured#{coverage_early(early)}</td>"
             end
      "<tr><th scope=\"row\">#{swatch(names, name)}#{name}</th>#{cell}</tr>"
    end
    "<table><thead><tr><th></th><th class=\"num\">latest</th><th class=\"num\">count</th></tr></thead><tbody>#{rows.join}</tbody></table>"
  end

  def self.coverage_early(point)
    return "" unless point

    "<span class=\"early-value\">preliminary #{say(point.value, :share)} (#{point.run.pending} awaiting review)</span>"
  end

  def self.recount_note(app, before, after)
    old, new = [before, after].map { _1.targets[app] }
    what = if old["pin"] != new["pin"] then "the app is at another revision"
           elsif old["patch"] != new["patch"] then patch_note(old["patch"], new["patch"])
           else "the count covers #{new['files']} files of the app, and #{old['files']} before"
           end
    "<p class=\"what\">From #{day(after.at)}, at the vertical line, #{what}. Compare shares on one side of it.</p>"
  end

  # The step at the line is the patch's and no gain of sigfactory.
  def self.patch_note(old, new)
    return "the app is measured with one line changed, which gives it types by itself" if new && old.nil?

    "the app is measured with #{new ? 'another patch' : 'no patch'}"
  end

  def self.coverage(runs)
    return "" if runs.empty?

    groups = COVERAGE.map do |coverage|
      "<details class=\"trend\"><summary>#{h(coverage.title)}</summary><p>#{h(coverage.what)}</p>" \
        "<div class=\"charts coverage\">#{APPS.map { coverage_figure(runs, _1, coverage) }.join}</div></details>"
    end
    <<~HTML
      <h3 id="coverage">Over time, with inference off and on</h3>
      <p>Each app at every measured commit of sigfactory, with <code>Sigfactory.infer_types</code> set to <code>false</code> and to <code>true</code>. The colored line has inference on, and the plain one has it off. A gap is a commit where the app was not measured. An interface and <code>void</code> count as typed here, as in the tables above.</p>
      #{groups.join}
    HTML
  end
end
