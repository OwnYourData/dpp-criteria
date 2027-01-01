#!/usr/bin/env ruby
# Writes what a runner built from this checkout checks against, as JSON on
# stdout ("What results are checked against" in CRITERIA-FORMAT.md):
#
#   ruby scripts/checked_against.rb [checkout]
#
# - criteria: this repository at its commit, with the date of the commit, a
#   link to exactly that state and to the list of criteria;
# - artifacts: the artifact sets that criteria name (check.releases[].artifacts
#   and check.artifacts), newest first, each with a link to its description at
#   the commit and, if the description names them, to the page of the
#   publisher and the archive it publishes (with its SHA-256);
# - guidance: the guidance documents that data points name in basis, per
#   regime; where guidance/ describes the document under that address, with
#   its id, page and SHA-256;
# - standards: the harmonised standards that criteria name in basis.
#
# The commit and its date come from `git log` in the checkout or, in a copy
# without .git, from the file COMMIT_INFO (the full commit on the first line,
# the committer date in ISO 8601 on the second). Only the Ruby standard
# library is used, so that every runner can build the file from its checkout.
require "yaml"
require "json"
require "open3"
require "date"

REPOSITORY = "https://github.com/OwnYourData/dpp-criteria".freeze
REGIME_LABELS = {
  "BATT" => "Battery passport data points", "ESPR" => "ESPR data points", "CPR" => "Construction product data points",
  "TOY" => "Toy passport data points", "EUDR" => "EUDR data points"
}.freeze

def load_yaml(path) = YAML.safe_load(File.read(path, encoding: "UTF-8"), permitted_classes: [Date])

def commit_info(root)
  file = File.join(root, "COMMIT_INFO")
  lines = if File.file?(file)
            File.read(file).lines.map(&:strip)
          else
            out, _err, status = Open3.capture3("git", "-C", root, "log", "-1", "--format=%H%n%cI")
            abort "checked_against.rb: #{root} has neither COMMIT_INFO nor a git history" unless status.success?
            out.lines.map(&:strip)
          end
  commit, date = lines
  abort "checked_against.rb: no full commit in #{file}" unless commit.to_s.match?(/\A[0-9a-f]{40}\z/)
  abort "checked_against.rb: no commit date in #{file}" if date.to_s.empty?
  [commit, date]
end

def referenced_artifacts(criteria)
  criteria.flat_map do |c|
    check = c["check"] || {}
    Array(check["artifacts"]) + Array(check["releases"]).map { |r| r["artifacts"] }
  end.compact.uniq
end

root = File.expand_path(ARGV[0] || File.join(__dir__, ".."))
commit, date = commit_info(root)
criteria = Dir[File.join(root, "criteria", "*", "*.yaml")].sort.map { |f| load_yaml(f) }
datapoints = Dir[File.join(root, "datapoints", "*", "*.yaml")].sort.map { |f| load_yaml(f) }

artifacts = referenced_artifacts(criteria).map do |id|
  a = load_yaml(File.join(root, "artifacts", "#{id}.yaml"))
  {
    "id" => a["id"], "name" => a["name"], "publisher" => a["publisher"], "version" => a["version"],
    "published" => a["published"]&.to_s, "page" => a["page"], "archive" => a["archive"],
    "description_url" => "#{REPOSITORY}/blob/#{commit}/artifacts/#{id}.yaml"
  }.compact
end.sort_by { |a| [a["published"] || "", a["version"]] }.reverse

documents = Dir[File.join(root, "guidance", "*.yaml")].sort.map { |f| load_yaml(f) }
guidance = datapoints.flat_map do |d|
  Array(d["basis"]).select { |b| b["kind"] == "guidance" }.map do |b|
    doc = documents.find { |g| b["url"] && g.dig("document", "url") == b["url"] }
    { "regime" => d["regime"], "label" => REGIME_LABELS.fetch(d["regime"], "#{d['regime']} data points"),
      "source" => b["source"], "url" => b["url"], "id" => doc&.fetch("id"), "version" => doc&.fetch("version"),
      "page" => doc&.fetch("page", nil), "sha256" => doc&.dig("document", "sha256"),
      "description_url" => doc && "#{REPOSITORY}/blob/#{commit}/guidance/#{doc['id']}.yaml" }.compact
  end
end.uniq.sort_by { |g| [g["regime"], g["source"]] }

standards = criteria.flat_map { |c| Array(c["basis"]) }.select { |b| b["kind"] == "harmonised-standard" }
                    .map { |b| b["source"] }.uniq.sort

puts JSON.pretty_generate(
  "criteria" => {
    "name" => "dpp-criteria", "repository" => REPOSITORY, "commit" => commit, "date" => date,
    "url" => "#{REPOSITORY}/tree/#{commit}", "list_url" => "#{REPOSITORY}/blob/#{commit}/criteria/README.md"
  },
  "artifacts" => artifacts,
  "guidance" => guidance,
  "standards" => standards
)
