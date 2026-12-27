# Prints TestFlight tester feedback (screenshot + crash submissions) for the given apps and saves the
# screenshots (App Store Connect API, read only). Ruby stdlib only. Never prints a secret or a tester e-mail.
# Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_PATH, APP_IDS ("name=appleId,..."), DAYS, OUT_DIR.
require 'openssl'
require 'net/http'
require 'json'
require 'base64'
require 'time'
require 'fileutils'

def b64u(s) = Base64.urlsafe_encode64(s, padding: false)

def token
  key = OpenSSL::PKey::EC.new(File.read(ENV.fetch('ASC_KEY_PATH')))
  head = { alg: 'ES256', kid: ENV.fetch('ASC_KEY_ID'), typ: 'JWT' }
  now = Time.now.to_i
  body = { iss: ENV.fetch('ASC_ISSUER_ID'), iat: now, exp: now + 1100, aud: 'appstoreconnect-v1' }
  input = "#{b64u(head.to_json)}.#{b64u(body.to_json)}"
  der = OpenSSL::ASN1.decode(key.sign(OpenSSL::Digest.new('SHA256'), input))
  raw = der.value.map { |i| i.value.to_s(2).rjust(32, "\x00")[-32, 32] }.join
  "#{input}.#{b64u(raw)}"
end

TOKEN = token
EMAIL = /[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/

def get(url)
  uri = URI(url.start_with?('http') ? url : "https://api.appstoreconnect.apple.com#{url}")
  req = Net::HTTP::Get.new(uri); req['Authorization'] = "Bearer #{TOKEN}"
  res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |h| h.request(req) }
  return JSON.parse(res.body) if res.code.to_i == 200
  puts "  GET #{uri.path} -> #{res.code} (#{res.code.to_i == 404 ? 'endpoint or app not found; skipped' : res.body.to_s.gsub(EMAIL, '[email]').gsub(/\s+/, " ")[0, 400]})"
  nil
end


# Which TestFlight group gets which build (read only). Prints no tester name, no e-mail and no group name.
ENV.fetch('APP_IDS').split(',').each do |pair|
  name, app = pair.split('=', 2)
  puts "\n== #{name} =="
  page = get("/v1/builds?filter[app]=#{app}&sort=-uploadedDate&limit=14&include=buildBetaDetail&fields[builds]=version,uploadedDate,expired,buildBetaDetail&fields[buildBetaDetails]=internalBuildState,externalBuildState") or next
  det = (page['included'] || []).to_h { |d| [d['id'], d['attributes']] }
  page['data'].each do |b|
    d = det[b.dig('relationships', 'buildBetaDetail', 'data', 'id')] || {}
    use = get("/v1/builds/#{b['id']}/metrics/betaBuildUsages")
    v = use && use.dig('data', 0, 'dataPoints', 0, 'values')
    puts "build #{b.dig("attributes", "version")} usage=#{v.to_json}"
  end
  groups = get("/v1/apps/#{app}/betaGroups?limit=50&fields[betaGroups]=isInternalGroup,hasAccessToAllBuilds,publicLinkEnabled") or next
  groups['data'].each_with_index do |g, i|
    a = g['attributes']
    n = get("/v1/betaGroups/#{g['id']}/betaTesters?limit=1&fields[betaTesters]=state")
    t = get("/v1/betaGroups/#{g['id']}/builds?limit=200&fields[builds]=version")
    list = (t ? t['data'] : []).map { |b| b.dig('attributes', 'version').to_i }.sort.reverse
    puts "group #{i + 1}: internal=#{a['isInternalGroup']} allBuilds=#{a['hasAccessToAllBuilds']} publicLink=#{a['publicLinkEnabled']} testers=#{n && n.dig('meta', 'paging', 'total')} builds=#{list.first(12).inspect}"
  end
end
# Sessions per tester, numbers only (no id, no name).
ENV.fetch('APP_IDS').split(',').each do |pair|
  name, app = pair.split('=', 2)
  r = get("/v1/apps/#{app}/metrics/betaTesterUsages?period=P7D&groupBy=betaTesters") or next
  r['data'].each_with_index { |t, i| puts "#{name} tester #{i + 1} 7 days: #{(t['dataPoints'] || []).map { |p| p['values'] }.to_json}" }
end
