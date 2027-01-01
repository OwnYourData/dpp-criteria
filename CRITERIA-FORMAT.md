# Criteria format

Every criterion is one YAML file under `criteria/<area>/<ID>.yaml`. Every listed
DPP service is one YAML file under `services/<slug>.yaml`. One file per entry
keeps pull requests small and free of merge conflicts. Both formats are checked
in CI against the JSON Schemas in `schema/`.

## Criterion

```yaml
id: DPP-API-013                 # stable, never reused; see "Identifiers" below
version: 1                      # bump on any change of meaning
status: active                  # proposed | active | deprecated
title: Lifecycle API provides ReadDPPById
statement: >-                   # paraphrase, never a quotation of licensed standard text
  The DPP lifecycle API MUST provide the method ReadDPPById.
level: MUST                     # MUST | SHOULD | MAY
basis:
  - source: EN 18222:2026
    clause: "4.2"
    kind: harmonised-standard   # regulation | harmonised-standard | draft-standard | standard | guidance | derived
target: service                 # passport | service | operator
method: automated               # automated | automated-auth | self-declared
requires_features: []           # criterion applies only if the service declares all of these
check:                          # required for automated / automated-auth
  type: http
  steps:
    - request: { method: GET, path: "/dpps/{dppId}" }
      expect:
        status: [200]
        content_type: application/json
        json:
          - { path: "$.digitalProductPassportId", equals: "{dppId}" }
catalogue_ref: DPP-API-013      # catalogue row(s) this criterion covers: one ID or a list
notes: ""
```

### Field rules

| Field | Rule |
|---|---|
| `id` | `DPP-<AREA>-<NNN>`. Areas follow the catalogue (API, DEX, ID, DAT, …). New criteria take the next free number in their area. A deprecated ID is never reused. |
| `version` | Integer, starts at 1. Bump when the statement, level, basis or check changes meaning. Typos do not bump. |
| `status` | New pull requests enter as `proposed`. A maintainer sets `active` after review. Only `active` criteria count in published results. |
| `statement` | English, one sentence, RFC 2119 keyword in capitals. Paraphrase the source. Do not paste text from licensed standards. |
| `basis` | At least one entry. `kind: harmonised-standard` is a standard cited in the Official Journal, `draft-standard` a standard not yet published (prEN, FprEN), `standard` any other published standard (ISO, W3C, …), including a published EN that is not, or not yet, cited in the Official Journal (EN 18239:2026, EN 18246:2026). When such an EN is cited, its entries change to `harmonised-standard`. `kind: derived` means an engineering inference from the other entries; it can never be the only entry of a `MUST`. |
| `target` | `passport`: observable by fetching a published passport (DPP linter). `service`: property of a DPP service (validator). `operator`: obligation of the economic operator; allowed only with `method: self-declared`. |
| `method` | `automated`: runs from the public internet with a test product identifier and test passport ID only. `automated-auth`: also needs test credentials supplied by the service operator. `self-declared`: the operator states conformance and links evidence; results show these separately and never as "passed". |
| `requires_features` | Feature flags from the controlled list below. Empty means "applies to every service". |
| `applies_if` | Passport criteria only. A list of JSON assertions (see `http`) on the fetched passport. If one does not hold, the result is `skipped`. |
| `catalogue_ref` | Catalogue rows whose check this criterion carries. Several rows that lead to the same check share one criterion, so a check counts only once in "N of M". |
| `check.type` | One of `http`, `tls`, `shacl`, `resolve`, `did`, `proof`, `links`, `html`, `element_ids`, `json_schema`, `registry`, `declaration`. Each type is implemented once in the runner; a pull request that needs a new type adds it to the runner in the same PR. A check accepts only the fields listed for its type below; any other key, including a misspelt one, is a schema error. |

### Placeholders in checks

| Placeholder | Value |
|---|---|
| `{base}` | `api_base` of the service entry |
| `{dppId}` | `test_data.dppId` |
| `{productId}` | `test_data.productId` |
| `{elementIdPath}` | `test_data.elementIdPath`, the JSONPath of a data element in the test passport |
| `{controlledElementId}` | `test_data.controlledElementId`, the elementId of a controlled data element in the test passport (one that a request without credentials must not receive) |
| `{controlledElementIdPath}` | `test_data.controlledElementIdPath`, the JSONPath of that controlled data element in the compressed representation |
| `{randomId}` | An ID that no service has issued: the runner's name, `-` and 32 random lowercase hexadecimal digits (128 bits), e.g. `dpp-validator-3f9c…`. It uses only unreserved characters (RFC 3986), so encoding never changes it. |
| `{now}` | Run time in UTC as `YYYY-MM-DDThh:mm:ssZ` (RFC 3339, whole seconds) |

`{randomId}` and `{now}` are fixed once per run and are the same in every
criterion of that run. Only these eight names are placeholders; any other text in
braces stays as written (e.g. the body `{not json` of DPP-API-007).

If a criterion uses a placeholder that has no value for the service (e.g.
`{elementIdPath}` without `test_data.elementIdPath`), the criterion is
`skipped` with that reason before any request is sent.

Where placeholders are substituted, and how:

- **Request `path`** (`http`): the value is percent-encoded. Every octet of
  its UTF-8 form outside the unreserved characters of RFC 3986
  (`A-Z a-z 0-9 - . _ ~`) is written as `%XX` with capital hex digits, so the
  value stays one path segment or one query value (`:`, `/`, `$`, `[` and `?`
  included). Text around the placeholders is sent as written in the
  criterion, so a criterion can contain encoded characters of its own (e.g.
  `%24%5B` in DPP-API-021).
- **Request `headers` and `body`**: the value is inserted as it is. In a body
  that is not a string, placeholders are substituted in the strings of the
  JSON value (member names and values) before it is serialised, so the value
  ends up correctly escaped as a JSON string. A string body is sent with the
  value inserted literally.
- **JSON assertions** (`path`, `equals`, `in`): in
  `equals` and `in` the value is inserted as it is. In a JSONPath a
  placeholder may stand only inside a string literal (`'…'` or `"…"`); the
  value is inserted escaped as RFC 9535 requires for that literal (`\` as
  `\\`, the enclosing quote with a backslash, control characters as
  `\uXXXX`), so it is compared literally whatever characters it contains. A
  placeholder outside a string literal makes the JSONPath unusable and the
  criterion `skipped` (see "Results").
- **Not substituted**: regular expressions (`matches`, `base_matches`),
  header assertions (`expect.headers`) and the JSONPaths of
  `compare_with_resolved` are used as written; a placeholder in such a path
  makes the JSONPath unusable and the criterion `skipped` (see "Results").

### Check types

- **http** — ordered `steps`, each with `request` (`method`, `path` relative to
  `{base}`, optional `headers`, `body`, `auth: none | token`, and with `auth: token`
  an optional `role` naming the test role whose token is sent) and `expect`
  (`status` list, `content_type`, optionally `content_type_with_warning`, `json` assertions with RFC 9535 JSONPath:
  `equals`, `exists`, `in`, `matches` (see "Regular expressions"), each with
  optional `severity: warning`; `headers` assertions on response header fields,
  see below; `body_equals_step: n` compares the body with that of step n). A
  string `body` is sent as is, any other value as JSON. A step may list
  `skip_if_status` (result `skipped`) and `warn_if_status` (result `warning`);
  `severity: warning` on a step turns any failure of that step into a
  `warning` (`error` is the default and need not be written). `base_matches` is a regular expression (see "Regular expressions") that must
  be found in the API base. `compare_with_resolved` on a step compares its
  response with the passport the product identifier resolves to, see
  "Comparison with the resolved passport".
- **tls** — properties of TLS and HTTP versions on the host and HTTPS port of
  the API base. `{base}` must be an `https` URL; otherwise the criterion fails.
  Each key below is one part of the check:
  - `valid_certificate: true` — a TLS handshake that verifies the certificate
    chain and the host name against the runner's trust store (the common
    public CA set, as shipped with the runner's operating system) succeeds.
  - `https_redirect: true` — `GET http://<host>:80<base path>/dpps/{dppId}`,
    without following redirects. Holds if the connection is refused or closed
    without a response, if the answer is a redirect (3xx) whose `Location`
    starts with `https://`, or if the status is 400 or higher (nothing is
    served over plain HTTP). Fails on 2xx, and on a redirect without
    `Location` or to a URL that is not `https`.
  - `min_version` — a handshake in which the runner offers every version it
    can, older ones included, must negotiate at least this version.
  - `reject_versions` (`ssl3`, `1.0`, `1.1`, `1.2`) — a handshake in which the
    runner offers only that version must fail.
  - `recommend_versions` (`1.3`) — a handshake in which the runner offers only
    that version should succeed; otherwise a `warning`.
  - `http_versions` with `require` and `reject` lists, tested with
    `GET {base}/dpps/{dppId}` on the HTTPS port of the API base only; plain
    HTTP on port 80 (redirect to HTTPS, ACME HTTP-01 challenges) is out of
    scope and covered by `https_redirect`. As a reference, the request is sent
    once with the runner's default negotiation; if that does not answer 2xx
    or 3xx, the versions in `require` and `reject` cannot be judged and are
    not tested. For each version the request is then sent over TLS forced to
    that version (ALPN offers only that protocol, no upgrade to another
    version).
    - **require**: the server must select that protocol in ALPN and answer
      2xx or 3xx.
    - **reject**: the version counts as **rejected** if no successful
      response comes back: the connection or the TLS handshake is aborted
      (including an ALPN `no_application_protocol` alert), the connection is
      closed or times out without a response, or the status is 400 or higher.
      A 2xx or 3xx status means the version is **not rejected**. Recommended
      for a DPP API: refuse the version already in ALPN, or answer 400 with
      the EN 18222 result object; 505 HTTP Version Not Supported is not among
      the status codes of EN 18222:2026 Table 15.

  Certificate verification is off in every part except `valid_certificate`,
  so that protocol behaviour is judged independently of the certificate.

  A runner should be able to test every value it may meet here. For versions
  its TLS library no longer offers (such as SSL 3.0 in OpenSSL 3), it may send
  a minimal ClientHello of its own and judge the server's first answer. A part
  the runner cannot test (a version it cannot offer, HTTP/3 without QUIC, a
  failed reference request) is **not tested**.

  Result: `failed` if any part fails. Otherwise `skipped`, with the reason, if
  any part was not tested: a criterion is never `passed` with an untested
  part. Otherwise `warning` if a recommended version is missing, otherwise
  `passed`. If the host does not accept a TCP connection on the HTTPS port at
  all, the criterion is `skipped`; availability is rated by DPP-ID-002.
- **shacl** — `structure`: name of a SOyA structure under `soya/`, published on
  soya.ownyourdata.eu. The passport fetched via `{productId}` is validated with
  `soya validate <structure>`; the results whose message starts with the
  criterion ID in brackets belong to the criterion (see
  [soya/README.md](soya/README.md)). Alternatively
  `shapes_select: content-specification | semantic-repository` picks shapes by
  the passport's `contentSpecificationIds` or from the Commission's semantic
  repository (none found → `skipped`).
- **resolve** — follow `{productId}` like a phone scanning a data carrier
  (plain HTTPS GET, no special headers). Without `expect` it expects a single
  passport object whose `uniqueProductIdentifier` equals the input; with
  `expect` those assertions apply instead. `accept` sets the Accept header.
  `further_requests` lists more requests to the same identifier, each with its
  own `accept` and `expect` and an optional `severity: warning` that turns any
  failure of that request into a `warning`; they run after the first request
  and are evaluated independently of it.
  With `history`, no request is sent for the criterion itself: the validator
  rates it from the results of the criterion `history.criterion` for the same
  example passport in its stored runs of the last `history.period_days` days,
  today's run included. Runs in which that criterion has no result are left
  out. The result is `failed` if that criterion failed in
  `history.fail_after_consecutive_runs` consecutive runs within the period,
  `warning` if it failed in single runs only, `passed` if it passed in every
  run, and `skipped` (`not_evaluated`) with fewer runs than
  `fail_after_consecutive_runs`. A single linter run skips such a criterion.
  Example (the first request must succeed; the header assertion and the second
  request only give warnings):

  ```yaml
  check:
    type: resolve
    accept: text/html
    expect:
      status: [200]
      content_type: text/html
      headers:
        - { name: Vary, contains: Accept, severity: warning }
    further_requests:
      - accept: "*/*"
        severity: warning
        expect:
          status: [200]
          content_type: application/json
  ```
- **did** — resolves the DIDs found at `paths` (non-DID values are skipped) and
  checks DID Core, DID Resolution and associated credentials against
  `vc_data_model`.
- **proof** — verifies the integrity proofs of the passport in `formats`
  (`vc-data-integrity`, `vc-jose-cose`, `did-oyd-log`), each with the key it
  names; no proof → `skipped`. With `key_from`, at least one verified proof has
  to be issued with a key of the DID at that path; otherwise a warning.
- **links** — checks every element of `element_type` for the `required`
  attributes and whether its URL answers; `unreachable` sets the severity.
- **html** — the HTML view of the passport. `{productId}` is requested like in
  `resolve`, with `Accept: text/html`, following redirects. If the final
  response is not status 200 with media type `text/html`, the criterion is
  `skipped` (`no_evidence`); whether the HTML view exists is rated by
  DPP-DAT-016. A check names at least one of the options below; with more
  than one, each applies.

  `external_resources: forbidden`: displaying the document must
  not make a browser fetch anything from another host. Counted are the URLs a
  browser fetches without user action:
  - `src` of `script`, `img`, `iframe`, `frame`, `embed`, `audio`, `video`,
    `source`, `track` and `input type="image"`; `srcset` of `img` and
    `source`; `poster` of `video`; `data` of `object`; `href` and
    `xlink:href` of SVG `image`;
  - `href` of `link` whose `rel` contains `stylesheet`, `icon`,
    `apple-touch-icon`, `mask-icon`, `manifest`, `preload`, `modulepreload`,
    `prefetch`, `prerender`, `preconnect` or `dns-prefetch`;
  - `url(…)` and `@import` in `style` elements and `style` attributes;
  - the target of `meta http-equiv="refresh"`.

  Relative URLs are resolved against `base href` if present, otherwise against
  the final response URL. A URL counts as external if its scheme is `http` or
  `https` (or it is protocol-relative) and its host differs from the host of
  the final response URL, compared case-insensitively and without the port;
  `data:`, `blob:` and other schemes are not counted. Links the user has to
  follow (`a href`, `form action`) are not counted, and resources that a
  script adds at run time cannot be seen in the document and are not checked.
  Finding: every external URL (the message names them).

  `device_features: forbidden`: the document must not use functions of the
  reader's device. The check is static; no script is run. Searched are the
  inline `script` elements with a JavaScript type (no `type`, a JavaScript MIME
  type or `module`), the event handler attributes (`on…`) and `javascript:`
  URLs of the document, and the scripts it loads from the host of the final
  response URL (`script src`, `link rel=modulepreload`; at most 10 scripts and
  the first 2 MB of each; a script that cannot be retrieved is not checked).
  The scripts are read as JavaScript tokens: comments, string literals,
  template literals and regular expressions are not code, and a name in them
  does not count. A use is one of these in the code:
  - location: a call of `getCurrentPosition` or `watchPosition`;
  - camera, microphone or screen: a call of `getUserMedia` or
    `getDisplayMedia`, or of a method of `mediaDevices`;
  - notifications: `Notification.requestPermission()`, `new Notification(…)`,
    a call of `showNotification` or of a method of `pushManager`;
  - contacts: a call of a method of `navigator.contacts`;
  - Bluetooth, USB, serial, HID or NFC: a call of a method of
    `navigator.bluetooth`, `navigator.usb`, `navigator.serial` or
    `navigator.hid`, `new NDEFReader(…)`;
  - motion and orientation sensors: a listener for the events `devicemotion`,
    `deviceorientation` or `deviceorientationabsolute`,
    `DeviceMotionEvent.requestPermission()`,
    `DeviceOrientationEvent.requestPermission()`, and `new` with
    `Accelerometer`, `Gyroscope`, `Magnetometer`, `AbsoluteOrientationSensor`,
    `RelativeOrientationSensor`, `LinearAccelerationSensor`, `GravitySensor`
    or `AmbientLightSensor`;
  - context or network information: reading a property of
    `navigator.connection`, a call of `getBattery`, `new IdleDetector(…)`,
    `IdleDetector.requestPermission()`;
  - one-time codes from SMS: `transport: ['sms']`;
  - app installation: a listener for `beforeinstallprompt`, a call of
    `getInstalledRelatedApps`;
  - device behaviour: a call of `navigator.vibrate` or of a method of
    `navigator.wakeLock`.

  A call is `m(…)` on any object, also `obj["m"](…)`, `m?.(…)`, `m.call(…)` and
  `m.apply(…)`. A listener is registered with `addEventListener` or `on` and
  the event name as first argument, or by assigning the `on…` property (not
  `null`). Hooking into an interface is not a use: testing whether it exists
  (in the head of `if` or `while`, with `&&`, `?`, a comparison, `!`,
  `typeof` or `in`), replacing its methods, or passing it to a function
  together with the name of one of its members as a string, as polyfills such
  as zone.js do.

  A doubt is a reference after which a use may follow that only running the
  script would show: a method named in the list above, a member of one of the
  interfaces (of `geolocation` only the methods named above) or
  `requestPermission` read without being called or replaced; one of the
  interfaces stored or passed on in any other way; one of the event names
  passed as an argument to another function than `addEventListener` or `on`. A script that cannot be read as JavaScript (for
  example a string literal that runs into a line break) is searched for the
  names of the interfaces as text, and every name found is a doubt.

  In the markup, counted as a use are an `iframe` whose `allow` grants
  `camera`, `microphone`, `geolocation`, `display-capture`, `bluetooth`,
  `usb`, `serial`, `hid`, `accelerometer`, `gyroscope`, `magnetometer`,
  `ambient-light-sensor`, `idle-detection` or `screen-wake-lock`; an `input`
  with a `capture` attribute; and the elements `permission` and
  `geolocation`. Code assembled at run time, obfuscated, or loaded by a
  script (dynamic `import`, `fetch`, workers) and scripts from other hosts are
  not seen. `tel:` and `sms:` links are followed by the reader and are not
  counted. Finding: every use, with the place (inline script, attribute or
  script URL); if there is none, every doubt.

  `markup_errors: forbidden`: the document must conform to the HTML standard
  as far as the Nu Html Checker (vnu, the checker behind validator.w3.org/nu)
  can tell. The runner sends the document as received, with the media type
  and charset of the response, to an instance of the checker that it runs
  itself; it must not send it to a public instance. Counted are the messages
  of type `error`, including errors the checker reports for CSS in `style`
  elements and attributes; warnings and other `info` messages are not
  counted. The checker runs no script and fetches nothing. If the runner has
  no checker, the checker does not answer, or it reports that it could not
  check the document (`non-document-error`), the criterion is `skipped`
  (`not_evaluated`). Finding: every error, with its line and the message of
  the checker.

  Result: `failed` if there is at least one finding (the message names up to
  10 of them), except that doubts of `device_features` without any use give
  a `warning`; otherwise `passed`.
- **element_ids** — the elementIds of the passport fetched via `{productId}`
  (EN 18223 4.1.2.3). In the expanded full serialization (EN 18223 Annex A,
  recognised by an `elements` array at the top level) the data elements are
  the objects with an `elementId` in the `elements` arrays of the passport and
  of its DataElementCollections and MultiValuedDataElements, and in the
  `value` array of a MultiValuedDataElement whose items are such objects.
  `unique` says where an elementId has to be unique:
  - `level`: within each of these arrays. In the compressed serialization
    (5.2) the elementIds are JSON member names; there no JSON object of the
    passport may contain a member name twice, checked on the passport as it
    was delivered (a JSON parser keeps only one of the two values). If the
    passport is not available as delivered, a passport in the compressed
    serialization is `skipped` (`not_evaluated`). Every repeated elementId is a
    violation.
  - `passport`: within the whole passport. An elementId used at two places is
    a warning; places that differ only in the item of a MultiValuedDataElement
    they belong to count as one, because the items repeat one structure. Only
    the expanded full serialization; a passport in the compressed
    serialization is `skipped` (`not_evaluated`).

  Result: `failed` on a violation, otherwise `warning` if there is a warning,
  otherwise `passed`. Whether the elements follow the data model is a matter
  of `shacl` (DPP-INT-005).
- **json_schema** — the passport fetched via `{productId}` against JSON Schemas
  (draft 2020-12) of a third-party artifact set.
  - `serialization: compressed` — the schemas describe the compressed
    serialization of EN 18223 (5.2). A passport in the expanded full
    serialization (an `elements` array at the top level, Annex A) is `skipped`
    (`not_evaluated`).
  - `releases` — one entry per release of the artifacts. The passport is
    validated against the first release whose `content_specification` it
    lists in `contentSpecificationIds`; if it lists none of them, the criterion
    is `skipped` (`not_evaluated`), for example for a release the criterion
    does not cover. Which passports a criterion concerns at all is said by
    `applies_if`. Each release has:
    - `artifacts` — the set by its id in `artifacts/` (see "Artifact sets");
      the runner provides its files unchanged and resolves `$ref` only within
      the set.
    - `content_specification` — the value that selects this release.
    - `schemas` — the `$id`s of the schemas the passport is validated against.
      An entry with `if_content_specification` applies only if the passport
      also lists that value. A schema that is not part of the artifact set
      makes the criterion `skipped` (`not_evaluated`).
    - `exclude_findings_of` — `$id`s of schemas, for example a core schema that
      the applied schemas include, whose findings this criterion does not
      report because other criteria check those attributes.
    - `vocabularies: true` — every string value of the passport that is an IRI
      `<scheme>#<name>` of a SKOS concept scheme of the artifact set must be a
      concept of that scheme. An IRI of the publisher's vocabularies whose
      scheme the set does not contain gives a warning.
    - `codes` — values that are codes of a controlled vocabulary: each value at
      `path` must be the `skos:notation` of a concept of the SKOS concept
      scheme `vocabulary` of the artifact set, compared without regard to case.
      `path` is an RFC 9535 JSONPath of the forms `$.<member>`,
      `$..<member>` (the member at any depth) and either followed by `[*]` or
      `.<member>` segments, for example `$.batteryChemistry[*].value`. `code`
      is the publisher's message code for such a finding. A vocabulary the set
      does not contain makes the criterion `skipped` (`not_evaluated`).

  Finding: every error of a schema, with the JSON Pointer of the value and,
  where the schema names one, the publisher's message code: under `message`
  (`{"type": "<code>"}`) or under `errorMessage`, keyed by the failing keyword
  (for a missing member, the code of that member); the alternatives of an
  `anyOf` or `oneOf` are reported as one finding. Result: `failed` if there is
  an error, a value that is not a concept of its scheme or not a code of its
  vocabulary, otherwise `warning` if there is a warning, otherwise `passed`.
- **registry** — what the EU DPP registry requires of the passport it
  retrieves at the product identifier; `rule` selects one requirement. All
  rules except `content_specifications` need a product identifier and are
  otherwise `skipped` (`not_evaluated`).
  - `content_specifications` with `artifacts` (ids of artifact sets): the
    release manifests (`manifest.json`) of the sets say which releases exist,
    in which layer (core, product group, subgroup), from and until when they
    are valid, which core releases a product group release works with and
    whether, and which, subgroup it requires. `contentSpecificationIds` must
    name one release of the core and one of the product group, the subgroup
    where required, releases that fit together and are valid on the day of the
    check; otherwise a violation. A content specification on the host of the
    manifests that none of them knows gives a warning. If the passport names
    no release the manifests know, only these warnings are given.
  - `redirects` with `max_redirects`: the request for the passport (Accept:
    application/json) may follow at most that many redirects, none from an
    HTTPS URL to an HTTP URL; otherwise a violation.
  - `size` with `max_bytes`: the body of that answer may have at most that
    many bytes; otherwise a violation.
  - `default_representation` with `serialization: compressed`: that answer,
    requested without any query parameter of its own, must be a JSON object
    without an `elements` array at the top level; otherwise a violation. A HEAD
    request to the product identifier that is not answered with 2xx gives a
    warning.
  - `product_identifier` with `path`: the string at the JSONPath (`$.<member>`)
    must equal the product identifier as requested, before any redirect;
    otherwise a violation.

  Result: `failed` on a violation, otherwise `warning` if there is a warning,
  otherwise `passed`.
- **declaration** — for `self-declared`: the service file must contain an entry
  under `declarations` with this criterion's ID, a `statement` and an
  `evidence` URL. The runner only checks presence and that the URL answers.

### Requests and steps (`http`)

Each request of an `http` step is sent on a new connection, with the runner's
default negotiation (HTTP/2 or HTTP/1.1 via ALPN) and certificate verification
on. Redirects are not followed: a 3xx answer is the response the step is
evaluated on. Unless the criterion sets them, the runner sends
`Accept: */*` and a `User-Agent` that names the runner; a header in
`request.headers` replaces the default of the same name (compared
case-insensitively). A `body` that is not a string is sent as JSON with
`Content-Type: application/json` unless the criterion sets `Content-Type`; a
string body is sent without a `Content-Type` of its own. A request that gets
no complete response within the runner's timeout fails its step.

The steps run in order, and every step runs even if an earlier one failed, so
that the result lists all failures. Per step:

- the status is in `skip_if_status`: if no earlier step has failed, the
  criterion is `skipped` and the remaining steps are not sent; if an earlier
  step has failed, the criterion is `failed`;
- the status is in `warn_if_status`: a `warning`, and `expect` is not
  evaluated;
- otherwise `expect` is evaluated (see "Order of evaluation within a
  request"), and `severity: warning` on the step turns its failures into
  warnings.

If the service cannot be reached at all, i.e. no TCP connection can be opened
(name not resolvable, connection refused or timed out), the criterion is
`skipped`, whatever earlier steps gave: availability is rated only by
DPP-ID-002. A failed TLS handshake or certificate is not "not reachable"; it
fails the step.

### Comparison with the resolved passport (`http`)

`compare_with_resolved` on an `http` step lists RFC 9535 JSONPaths. It
compares the response of the step with the passport that `{productId}`
resolves to, for example a back-up copy with the current passport
(DPP-STO-019). The runner fetches that passport once per run, like the first
request of a `resolve` check with `Accept: application/json` (plain HTTPS GET,
redirects followed), and expects status 200 and a single JSON object. Each
path must select exactly one value in that passport, and at least one value
it selects in the response body of the step must equal it, compared as JSON
values as in JSON assertions.

The comparison is evaluated only if `status` and `content_type` of the step's
`expect` hold, like the other parts of `expect` (see "Order of evaluation
within a request"). A difference fails the step, or gives a warning if the
step has `severity: warning`. If the passport cannot be fetched as a single
JSON object, or a path does not select exactly one value in it, the criterion
is `skipped` with `no_evidence`.

### JSON assertions

The `path` of a JSON assertion (RFC 9535) selects a node list. `exists: true`
holds if the list is not empty, `exists: false` if it is empty. `equals`, `in`
and `matches` hold if at least one selected value satisfies them, so a path
with several matches (e.g. `$..[?@ == '{dppId}']`) only needs one; an empty
list fails them. Values are compared as JSON values: `1` equals `1.0`, and
objects are equal regardless of member order.

### Header assertions

`expect.headers` (in `http` and `resolve`) is a list of assertions on response
header fields. `name` is the field name, matched case-insensitively; several
fields with the same name are combined into one comma-separated value
(RFC 9110 5.3). Each assertion has at least one of: `exists` (true/false),
`equals` (whole value, exact), `contains` (the value, split at commas and
trimmed, has a member equal to this string, compared case-insensitively),
`matches` (regular expression searched in the combined value, see "Regular
expressions"). A missing field fails every assertion except `exists: false`.
`severity: warning` works as for JSON assertions.

### Order of evaluation within a request

For each request (an `http` step, the first `resolve` request or one of its
`further_requests`), `status` and `content_type` are evaluated first. Only if
both hold are `headers`, `json` and `body_equals_step` of the same `expect`
evaluated, and for an `http` step `compare_with_resolved`; otherwise they are
not evaluated and give no message of their own, because they would describe a
different response than the one the criterion is about. The failed `status` or `content_type` alone decides the outcome of
that request.

`content_type` compares the media type of the response without its parameters
(`charset` and the like), case-insensitively. If it names a JSON media type
(`application/json` or a `+json` type), the body must also parse as JSON, and
this belongs to the `content_type` check. In `resolve` the body must moreover
be a single JSON object, since the request fetches one passport; in `http` any
JSON value is accepted (a data element in the compressed representation may be
a bare value, see DPP-API-021).

`content_type_with_warning` (only together with `content_type`) lists media
types that satisfy `content_type` with a `warning` instead of a failure, for a
format a standard allows besides the requested one (e.g. `application/ld+json`
for a request for `application/json`, see DPP-DAT-003). They are compared like
`content_type`; for a JSON media type the body must parse as JSON as above. The
warning names the media type received and the one requested, and the other
parts of `expect` are evaluated as if `content_type` held.

### Regular expressions

`matches` in JSON and header assertions and `base_matches` use ECMA-262
(JavaScript) regular expression syntax, the same dialect as the JSON Schema
keyword `pattern`, without flags; CI rejects patterns that are not valid
ECMA-262. The pattern is searched anywhere in the value, not implicitly
anchored: write `^` and `$` to match the whole value. Matching is
case-sensitive. To stay portable across runners, use only literals, character
classes, quantifiers, alternation, groups and the anchors `^` and `$`; no
inline flags such as `(?i)`, lookaround, backreferences or named groups.
Patterns must not depend on how characters outside the Basic Multilingual
Plane are counted (ECMA-262 without flags counts UTF-16 code units, other
engines count code points); results in such cases are not defined. The same
rules apply to `matches` in `applies_if`, which uses JSON assertions.

Regular expressions inside a JSONPath expression, i.e. the arguments of the
RFC 9535 functions `match()` (whole value) and `search()` (anywhere in the
value), follow RFC 9535 and therefore I-Regexp (RFC 9485), not ECMA-262.
Such patterns must be valid I-Regexp. In I-Regexp `^` and `$` are ordinary
characters, but many regular expression engines read them as anchors, so a
pattern must not contain an unescaped `^` or `$` outside a character class:
use `match()` for a whole-value match and `search()` for a match anywhere.
For a literal `^` write `\^` (a valid I-Regexp escape); for a literal `$`
write `[$]` (`\$` is not valid I-Regexp). Inside a character class both are
literal, and `[^…]` negates the class as usual. A runner checks these
patterns before evaluating the JSONPath; an invalid pattern, or one with an
unescaped `^` or `$` outside a character class, is treated as unusable (see
"Results") instead of letting the function return false. CI checks every
JSONPath of the criteria in the same way
(`scripts/check_jsonpath_patterns.py`).

`matches` holds only if the value is a JSON string in which the pattern is
found. A number, boolean, `null`, array or object never satisfies `matches`
and is not converted to a string; use `equals` or `in` for those.

### Results

Each run gives every applicable criterion one result: `passed`, `failed`,
`warning` (passed, with a remark) or `skipped` (condition not met, feature not
declared or data not available). In "N of M", `passed` and `warning` count as
passed and `failed` counts against it; `skipped` does not enter it. The number
of warnings is reported next to it, e.g. "5 of 5 automated checks passed,
1 warning": the warning is one of the five.

A `skipped` result carries a `reason` (text for people) and a `reason_code`
(for grouping and display). Each skip described in this document maps to
exactly one code:

| `reason_code` | Meaning | Examples |
|---|---|---|
| `not_applicable` | The criterion does not concern this service or passport, or on our own test instance it would describe the test environment rather than the software. | a feature in `requires_features` the service neither declares nor lists under `not_implemented`; an `applies_if` assertion does not hold; no DID at the `did` paths; a status in `skip_if_status`; a `tls` check or a criterion under `test_instance.not_applicable` on a test instance |
| `not_implemented` | The service lists a feature in `requires_features` under `not_implemented` (see "Service"). | `write-api` of a read-only service |
| `no_evidence` | The check needs evidence that the passport or service does not provide. | `proof` without any integrity proof; `html` without an HTML view; `compare_with_resolved` without a passport to compare with |
| `needs_credentials` | The check needs test credentials the runner does not have. | `method: automated-auth`; a step with `auth: token` |
| `not_sent` | A read-only run (see below) does not send a step of the check. | a step with `POST` or `PATCH` |
| `unreachable` | No TCP connection to the service (see "Requests and steps"). | name not resolvable, connection refused |
| `not_evaluated` | The runner cannot evaluate the check as specified. | check type, or a part of a check, not implemented; self-declarations not evaluated; a placeholder without value; an unusable regular expression or JSONPath; a part the `tls` check cannot test; no shapes available; `json_schema` with a passport in the expanded full serialization, without a content specification of one of its releases, or with a schema, vocabulary or artifact set the runner does not have; `registry` without a product identifier where the rule needs one; `html` with `markup_errors` and no Nu Html Checker; a criterion file that does not match the schema; an error in the runner |

`not_applicable` and `not_implemented` describe the service; `not_sent`,
`needs_credentials`, `unreachable` and `not_evaluated` describe the run. The
results list each code separately; none of them enters "N of M".

**Read-only run.** A runner may offer a run that sends only `GET`, `HEAD` and
`OPTIONS` requests. A criterion with a step that uses another method is then
`skipped` with `not_sent` before any of its requests is sent, so that no
partial result is reported. Operator entries are checked in full every day;
entries from our own research only with read-only runs, at most once a week,
or in full on our own test instance (see "Service").

**Test instance.** Open software without a public instance can be checked on a
short-lived test instance of our own (`check.mode: test-instance-weekly`):
once a week the runner starts the current release as the published setup
(`test_instance.setup`) describes, gives it the test passport of the setup,
runs all criteria in full and discards the instance afterwards. The results
name the software version. On a test instance, `tls` checks (certificate, TLS
and HTTP versions) are `skipped` with `not_applicable`, because they would
measure our test environment rather than the software; so are the criteria
listed under `test_instance.not_applicable`, with the reason given there.

A regular expression that the runner cannot evaluate as specified above
(invalid, or valid but outside the portable subset; for JSONPath functions an
invalid I-Regexp or one with an unescaped `^` or `$` outside a character
class) makes the criterion
`skipped` with that reason, before any request is sent. It never leads to
`failed`. CI already rejects patterns that are not valid ECMA-262. The same
holds for a JSONPath that is not valid RFC 9535 after substitution, that
has a placeholder outside a string literal, or that is listed under
`compare_with_resolved` and has a placeholder at all (see "Placeholders in
checks").

### Artifact sets

`artifacts/<id>.yaml` describes a set of files from a third party that a check
uses, today the JSON Schemas and vocabularies of `json_schema` and the release
manifests of `registry`
(`schema/artifact.schema.json`). The repository holds only this description,
never the files:

- `name`, `version`, `publisher`, `published` and `licence` (SPDX identifier,
  the licence's URL and, in `text`, where the runner fetches the licence text
  and its SHA-256);
- `archive`: the publication of the publisher and its SHA-256, if the files
  come from an archive;
- `page`: the page of the publisher where it offers the current release, if
  there is one;
- `source.url`: where the runner fetches the files, with `files` listing each
  file's `path` in the set, its `source` below `source.url` and its SHA-256.

A runner fetches the files when it is built, rejects every file whose SHA-256
differs, and ships them unchanged together with the licence text and the
description. A check names the set by its `id`.

### What results are checked against

`scripts/checked_against.rb` writes, as JSON, what a runner built from a
checkout of this repository checks against (`schema/checked-against.schema.json`):

- `criteria`: the commit of the checkout and its date, with links to exactly
  that state and to the list of criteria;
- `artifacts`: the artifact sets that criteria name, newest first, each with a
  link to its description at that commit and, where the description has them,
  its `page` and `archive`;
- `guidance`: the guidance documents that data points name in `basis`, per
  regime; where `guidance/` describes the document under the same address,
  with its `id`, `version`, `page` and the SHA-256 of the document;
- `standards`: the harmonised standards that criteria name in `basis`.

A runner builds this file when it is built and shows it next to its results,
together with the sentence that results are no certification. Nothing in it
is maintained by hand: it changes with the criteria, artifact sets, guidance
documents and data points it is built from.

With the `archive` of the newest artifact set and the SHA-256 of a guidance
document, a runner can tell that the publisher now serves something else
under the same address, for example a newer release.

### Guidance documents

`guidance/<id>.yaml` (`schema/guidance.schema.json`) describes a guidance
document that data points follow: `name`, `version`, `publisher`,
`published`, the `page` of the publisher where it offers the current version
and the `document` (its address and the SHA-256 of the version the data
points follow). The document itself is not in this repository.

### Controlled feature flags

`fine-granular-api`, `write-api`, `historical-versions`, `access-levels`,
`backup-provider`, `registry-integration`, `battery`, `pcds`.

## Service

Every service in the list is one file `services/<id>.yaml`. An entry comes
from one of two sources, recorded in `entry.source`:

- `operator`: added by pull request from the operator, or with the operator's
  written consent linked in the pull request (`consent`). Checked in full every
  day (`check.mode: full-daily`).
- `research`: added from the maintainers' own research and marked as such
  wherever results are shown. The information may be incomplete or out of
  date. Checked read-only, at most once a week, without credentials
  (`check.mode: read-only-weekly`); for open software without a public
  instance, in full once a week on a short-lived test instance of our own
  (`check.mode: test-instance-weekly`); or not at all (`check.mode: none`, with
  the reason).

```yaml
id: ownyourdata-dpp-service
name: OwnYourData DPP Service
url: https://dpp-service.ownyourdata.eu/   # web page of the service or software
operator:                              # who runs the service or publishes the software
  name: OwnYourData
  url: https://www.ownyourdata.eu
  country: AT                          # ISO 3166-1 alpha-2
entry:
  source: operator                     # operator | research
  as_of: 2026-10-18                    # date the information was last checked
licence:
  text: Apache-2.0                     # as shown to people
  spdx: [Apache-2.0]                   # SPDX identifiers, empty if none applies
source_code: https://github.com/OwnYourData/dpp-service-public   # optional
example_passports:                     # optional, at most 4, checked with dpplint
  - product_id: https://dpp.oydapp.eu/01/09520123456788/21/000001
    label: reference passport
check:
  mode: full-daily                     # full-daily | read-only-weekly | test-instance-weekly | none
  # reason: needs_credentials          # with mode none: needs_credentials | no_public_instance | no_en18222_paths
contact: office@ownyourdata.eu         # address for questions about results
api_base: https://dpp-service.ownyourdata.eu/dpp/v1
features: [fine-granular-api, write-api, historical-versions]
not_implemented: []                   # optional, e.g. [access-levels]
test_data:
  productId: https://dpp.oydapp.eu/01/09520123456788/21/000001
  dppId: did:oyd:zQmTMPiMZ6mUg5bVXQxkuZ1JCgmtKE9QNu514EdMUydq9zL
  elementIdPath: $.ProductIdentification.ModelIdentifier   # needed for fine-granular-api
  controlledElementId: DismantlingInformation   # needed for access-levels
  controlledElementIdPath: $.DismantlingInformation   # access-levels with fine-granular-api
credentials: none                     # none | secret:<NAME>  (repository secret, never in the file)
declarations:
  - criterion: DPP-OPS-006
    statement: Test and production environments are separated.
    evidence: https://example.org/ops-doc
notes: ""                             # optional remarks shown with the entry
listed_since: 2026-10-01
```

Rules:

- Every entry has `entry`, `licence` and `check`. Operator entries also need
  `contact`, `api_base`, `features`, `test_data` and `credentials`, and are
  checked with `check.mode: full-daily`.
- Research entries use `check.mode: read-only-weekly`, `test-instance-weekly`
  or `none`. They carry no `declarations`, no `consent` and no credentials
  (`credentials` is absent or `none`); `contact` is optional. `test_data` is
  given only if a public test passport is known; without it, criteria that
  need one are `skipped`. Feature flags in a research entry describe what
  public documentation, the published software or a public instance shows.
- An entry that is checked on its own instance (`full-daily`,
  `read-only-weekly`) needs an `api_base`. With `check.mode: none`,
  `check.reason` says why:
  `needs_credentials` (the EN 18222 paths answer only with credentials),
  `no_public_instance` (software without a public instance) or
  `no_en18222_paths` (no EN 18222 paths found).
- A research entry with `check.mode: test-instance-weekly` describes open
  software that we run ourselves for the check. It has `test_instance` and
  `features`, but no `api_base` and no `test_data`: the setup provides both.
  `test_instance.configuration` says how the instance is configured, and
  `test_instance.not_applicable` lists criteria whose result would describe
  that configuration rather than the software, each with the reason:

  ```yaml
  check:
    mode: test-instance-weekly
  test_instance:
    setup: https://github.com/OwnYourData/dpp-validator/tree/main/test-instances/eclipse-basyx-dpp-api
    configuration: Current release, configured as in the example of the project, without access control.
    not_applicable:
      - criterion: DPP-SEC-001
        reason: The test instance runs without access control.
  features: [fine-granular-api, write-api, historical-versions]
  ```
- An operator can correct a research entry or take it over by pull request; it
  then becomes an operator entry (`entry.source: operator`). An operator who
  does not want the service listed can ask for the research entry to be
  removed, by issue or e-mail. Feedback is very welcome.
- `features` lists what the service offers. `not_implemented` (optional)
  lists feature flags the service does not offer yet although they concern
  it, e.g. a write API that is planned. Criteria that require such a feature
  are `skipped` with `not_implemented` instead of `not_applicable`. A flag
  may not appear in both lists.
- `test_data` must point to a passport that stays online for as long as the
  service is listed. It is ideally a passport made for this purpose.
- `example_passports` lists up to four product identifiers of published
  passports. dpp-validator checks them with dpplint in the same run as the
  service. A sample file is not a product identifier and is not listed here.
- Credentials are never stored in the repository. An operator who wants
  `automated-auth` checks provides a test token as a repository secret via the
  maintainers, one per `role` that the criteria name (e.g. `granted` and
  `not-granted` for DPP-ACC-003).

## Results wording

Results report "N of M automated checks passed" per service and run, plus the
number of warnings and the list of self-declarations. Results of research
entries say that the entry comes from our own research. Results never state
that a service is "conformant" or "certified": passing checks is not a
presumption of conformity.

## Identifiers

IDs from the catalogue (DPP System Requirements Catalogue, version 4.1) keep
their number. Criteria that do not come from the catalogue take the next free number
in their area.
