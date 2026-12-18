#!/usr/bin/env bash

set -e

# One request for all tags and their dates: the per-tag pages fail (HTTP 502)
# for some tags on git.openwrt.org, the tag list has every tag's date too.
REFS_PAGE="$(curl -sf --retry 3 --retry-delay 2 "https://git.openwrt.org/openwrt/openwrt/refs/tags")"

get_all_tags() {
	printf '%s\n' "$REFS_PAGE" | \
		sed -rne "s#^.*<a href='[^']+'>v([0-9.rc-]+)</a>.*\$#\1#p" | \
		sort --version-sort
}

get_release_date() {
	printf '%s\n' "$REFS_PAGE" | \
		sed -rne "s#^.*>v${1//./\\.}</a>.*title='([0-9]{4}-[0-9]{2}-[0-9]{2}) .*\$#\1#p" | \
		head -n 1
}

TAG_LIST="$(get_all_tags)"

REPO_ROOT="${REPO_ROOT:-/home/mirror/downloads/releases}"

HISTORIC_VERSIONS="0.9 7.06 7.07 7.09 8.09 8.09.1 8.09.2 10.03 10.03.1 12.09 14.07 15.05 15.05.1"

# releases moved to object storage, same file dir-index.cgi reads for /releases/
ARCHIVED="$(sed -e 's/#.*//' -e 's#^[[:space:]]*\([^[:space:]/]*\).*#\1#' "$REPO_ROOT/.archived" 2>/dev/null || true)"

# release is available: either still on this server or archived
has_release() {
	[ -d "$REPO_ROOT/$1/" ] || printf '%s\n' "$ARCHIVED" | grep -qxF "$1"
}

upcoming_base=
upcoming_version=
upcoming_date=
stable_base=
stable_version=
stable_date=
oldstable_base=
oldstable_version=
oldstable_date=
archive_list=

for version in $TAG_LIST; do
	base=$(echo "$version" | sed -re 's#^([0-9]+)\.([0-9]+)\..+$#\1.\2#')

	# check if corresponding directory exists
	if ! has_release "$version"; then
		continue
	fi

	# rc version
	if [ "$version" != "${version%-rc*}" ]; then
		if [ "$base" != "$stable_base" ]; then
			upcoming_base=$base
			upcoming_version=$version
		fi

		continue
	fi

	# releases
	if [ "$base" != "$stable_base" ]; then
		oldstable_version=$stable_version
		oldstable_base=$stable_base
	fi

	stable_version=$version
	stable_base=$base
done

# some sanity checks
[ -n "$TAG_LIST" ] || { echo "Failed to obtain list of tags" >&2; exit 1; }

[ -z "$oldstable_version" ] || oldstable_date=$(get_release_date "$oldstable_version")
[ -z "$upcoming_version" ] || upcoming_date=$(get_release_date "$upcoming_version")
[ -z "$stable_version" ] || stable_date=$(get_release_date "$stable_version")

[ -z "$oldstable_version" -o -n "$oldstable_date" ] || { echo "Failed to obtain oldstable release date" >&2; exit 1; }
[ -z "$upcoming_version" -o -n "$upcoming_date" ] || { echo "Failed to obtain upcoming release date" >&2; exit 1; }
[ -z "$stable_version" -o -n "$stable_date" ] || { echo "Failed to obtain stable release date" >&2; exit 1; }

[ -n "$stable_version" ] || { echo "No stable version found" >&2; exit 1; }

for tuple in $HISTORIC_VERSIONS $TAG_LIST; do
	version=$tuple

	case "$version" in
	*-rc*|"${stable_version}"|"${oldstable_version}")
		continue
	;;
	0.9)
		name="Whiterussian $version"
		link="whiterussian/$version/"
	;;
	[78].*)
		name="Kamikaze $version"
		link="kamikaze/$version/"
	;;
	10.*)
		name="Backfire $version"
		link="backfire/$version/"
	;;
	12.*)
		name="Attitude Adjustment $version"
		link="attitude_adjustment/$version/"
	;;
	14.*)
		name="Barrier Breaker $version"
		link="barrier_breaker/$version/"
	;;
	15.*)
		name="Chaos Calmer $version"
		link="chaos_calmer/$version/"
	;;
	*)
		# skip tags without a release on the server or in the archive
		has_release "$version" || continue

		case "$version" in
		17.*) name="LEDE $version" ;;
		*) name="OpenWrt $version" ;;
		esac
		link="releases/$version/targets/"
	;;
	esac

	case "$version" in
	0.9|[78].*|1[0245].*) series="Legacy Codename Releases" ;;
	*) series="${name% *} ${version%.*}" ;;	# "OpenWrt 23.05"
	esac

	# newest first, as "series|name|link" lines. Links are relative:
	# downloads.openwrt.org serves everything (old releases from object
	# storage via the CDN), archive.openwrt.org is retired
	archive_list="$series|$name|$link"$'\n'"$archive_list"
done

# one collapsible box per series, e.g. "OpenWrt 23.05 (6 releases)"
archive_html=
while [ -n "$archive_list" ]; do
	series="${archive_list%%|*}"
	items=
	count=0
	while [ -n "$archive_list" ] && [ "${archive_list%%|*}" = "$series" ]; do
		line="${archive_list%%$'\n'*}"
		archive_list="${archive_list#*$'\n'}"
		rest="${line#*|}"
		items="$items"$'\t\t\t\t<li><a href="'"${rest#*|}"'">'"${rest%%|*}"$'</a></li>\n'
		count=$((count + 1))
	done
	[ "$count" = 1 ] && plural= || plural=s
	archive_html="$archive_html"$'\t\t<details class="hp-series">\n'
	archive_html="$archive_html"$'\t\t\t<summary>'"$series"' <span class="hp-series-count">'"$count release$plural"$'</span></summary>\n'
	archive_html="$archive_html"$'\t\t\t<ul>\n'"$items"$'\t\t\t</ul>\n\t\t</details>\n'
done

cat <<HEADER
<!DOCTYPE html>
<html lang="en"><head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>OpenWrt Downloads</title>
<link rel="stylesheet" href="style.css">
</head>
<body>
<div class="hp-header">
	<div class="hp-logo"><img src="logo.svg" width="48" height="58" alt="OpenWrt"></div>
	<div>
		<h1>OpenWrt Downloads</h1>
		<p class="hp-subtitle">Firmware images, SDKs and toolchains for every supported device.</p>
	</div>
</div>
<hr>
<div class="hp-cards">
	<div class="hp-card hp-card-primary">
		<div class="hp-card-badge">Stable</div>
		<h2><a href="releases/${stable_version}/targets/">OpenWrt ${stable_version}</a></h2>
		<p>The current recommended release for all users.<br>Released: ${stable_date}</p>
		<a class="hp-btn" href="releases/${stable_version}/targets/">Download</a>
	</div>
HEADER

if [ -n "$upcoming_version" ]; then
cat <<UPCOMING
	<div class="hp-card hp-card-upcoming">
		<div class="hp-card-badge">Upcoming</div>
		<h2><a href="releases/${upcoming_version}/targets/">OpenWrt ${upcoming_version}</a></h2>
		<p>Release candidate &mdash; ${upcoming_base} will succeed ${stable_base}.<br>Released: ${upcoming_date}</p>
		<a class="hp-btn hp-btn-secondary" href="releases/${upcoming_version}/targets/">Download RC</a>
	</div>
UPCOMING

# NB: show either upcoming or oldstable, this is done to mimic historic behavior
elif [ -n "$oldstable_version" ]; then
cat <<OLDSTABLE
	<div class="hp-card">
		<div class="hp-card-badge">Old Stable</div>
		<h2><a href="releases/${oldstable_version}/targets/">OpenWrt ${oldstable_version}</a></h2>
		<p>Outdated, but still receives limited security and bug fixes for some time.<br>Released: ${oldstable_date}</p>
		<a class="hp-btn hp-btn-secondary" href="releases/${oldstable_version}/targets/">Download</a>
	</div>
OLDSTABLE
fi

cat <<FOOTER
	<div class="hp-card">
		<div class="hp-card-badge">Development</div>
		<h2><a href="snapshots/targets/">Snapshots</a></h2>
		<p>Automated daily builds from the development master branch. Not tested, use them at your own risk.</p>
		<a class="hp-btn hp-btn-secondary" href="snapshots/targets/">Browse snapshots</a>
	</div>
</div>
<div class="hp-section">
	<h3>Release Archive</h3>
	<p>Older releases &mdash; generally out of date and no longer maintained.</p>
	<div class="hp-archive">
$archive_html	</div>
</div>
<footer>Open Source Downloads supported by <a href="https://www.fastly.com/">Fastly CDN</a>.</footer>
</body></html>
FOOTER
