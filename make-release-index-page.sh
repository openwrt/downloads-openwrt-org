#!/usr/bin/env bash

set -e

get_all_tags() {
	curl -s "https://git.openwrt.org/openwrt/openwrt/refs/tags" | \
		sed -rne "s#^.*<a href='[^']+'>v([0-9.rc-]+)</a>.*\$#\1#p" | \
		sort --version-sort
}

get_release_date() {
	curl -s "https://git.openwrt.org/openwrt/openwrt/tag/?h=v$1" | \
		sed -rne 's#^<tr><td>tag date</td><td>([0-9]{4}-[0-9]{2}-[0-9]{2}).+</td></tr>$#\1#p'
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
		link="/whiterussian/$version/"
	;;
	[78].*)
		name="Kamikaze $version"
		link="/kamikaze/$version/"
	;;
	10.*)
		name="Backfire $version"
		link="/backfire/$version/"
	;;
	12.*)
		name="Attitude Adjustment $version"
		link="/attitude_adjustment/$version/"
	;;
	14.*)
		name="Barrier Breaker $version"
		link="/barrier_breaker/$version/"
	;;
	15.*)
		name="Chaos Calmer $version"
		link="/chaos_calmer/$version/"
	;;
	*)
		# skip tags without a release on the server or in the archive
		has_release "$version" || continue

		case "$version" in
		17.*) name="LEDE $version" ;;
		*) name="OpenWrt $version" ;;
		esac
		link="/releases/$version/targets/"
	;;
	esac

	# relative: everything is served by downloads.openwrt.org (old releases
	# from object storage via the CDN), archive.openwrt.org is retired
	archive_list=$'\t\t<li><a href="'"${link#/}"'">'"$name"'</a></li>'$'\n'"$archive_list"
done

cat <<HEADER
<!DOCTYPE html PUBLIC "-//W3C//DTD HTML 3.2//EN">
<html><head>
<meta http-equiv="content-type" content="text/html; charset=utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>OpenWrt Downloads</title>
<style type="text/css">
  html, body {
    margin: 0;
    padding: 0;
    height: 100%;
  }
  body {
    color: #333;
    padding: 2em 1em;
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
    width: 90%;
    max-width: 1100px;
    margin: auto;
    font-size: 14px;
    -webkit-text-size-adjust: 100%;
    background-color: #f5f8fa;
  }
  h1 {
    font-size: 17px;
    line-height: 1.4em;
    color: #002843;
  }
  h2 {
    font-size: 15px;
    line-height: 1em;
    color: #002843;
  }
  h3 {
    font-size: 14px;
    line-height: 1em;
    color: #002843;
  }
  hr {
    border: none;
    border-top: solid 3px #002843;
  }
  a:link, a:visited {
    color: #00ace2;
    font-weight: bold;
    text-decoration: none;
  }
  a:hover, a:active, a:focus {
    color: #002843;
    text-decoration: underline;
  }
  @media (max-width: 800px) {
    body {
      width: 100%;
      padding: 1em 0.5em;
    }
  }
  @media (prefers-color-scheme: dark) {
    body {
      background: #1a1a2e;
      color: #ccc;
    }
    h1, h2, h3 {
      color: #e0e0e0;
    }
    hr {
      border-top-color: #4dc9f6;
    }
    a:link, a:visited {
      color: #4dc9f6;
    }
    a:hover, a:active, a:focus {
      color: #9ee5ff;
    }
  }
</style>
</head>

<body>
<h1>OpenWrt Downloads</h1>
<div>
	<p>
		Welcome to the OpenWrt download area. Follow the links below to find the
		appropriate directory.
	</p>
	<hr>

HEADER

if [ -n "$stable_version" ]; then
cat <<STABLE
	<h2>Stable Release</h2>
	<p>
		The current stable OpenWrt ${stable_base} release is linked below. It is adviced
		to use the latest available release if possible.
	</p>
	<ul>
		<li>
			<strong><a href="releases/${stable_version}/targets/">OpenWrt ${stable_version}</a></strong><br>
			<small>Released: ${stable_date}</small><br /><br />
		</li>
	</ul>
	<hr>

STABLE
fi

if [ -n "$upcoming_version" ]; then
cat <<UPCOMING
	<h3>Upcoming Stable Release</h3>
	<p>
		OpenWrt ${upcoming_base} will be the successor of the ${stable_base} series. It is currently in the
		release candidate phase and will replace the current stable release once finalized.
	</p>
	<ul>
		<li>
			<strong><a href="releases/${upcoming_version}/targets/">OpenWrt ${upcoming_version}</a></strong><br>
			<small>Released: ${upcoming_date}</small><br/><br/>
		</li>
	</ul>
	<hr>

UPCOMING

# NB: show either upcoming or oldstable, this is done to mimic historic behavior
elif [ -n "$oldstable_version" ]; then
cat <<OLDSTABLE
	<h3>Old Stable Release</h3>
	<p>
		The OpenWrt ${oldstable_base} release is considered outdated but will still receive
		limited security and bug fixes for some time.
	</p>
	<ul>
		<li>
			<strong><a href="releases/${oldstable_version}/targets/">OpenWrt ${oldstable_version}</a></strong><br>
			<small>Released: ${oldstable_date}</small><br /><br />
		</li>
	</ul>
	<hr>

OLDSTABLE
fi

cat <<FOOTER
	<h3>Development Snapshots</h3>
	<p>
		Development snapshots are automatic unattended daily builds of the current
		OpenWrt development master branch. Bear in mind that these images are generally
		not tested, use them at your own risk.
	</p>
	<ul>
		<li><a href="snapshots/targets/">Snapshot download</a></li>
	</ul>
	<hr>

	<h3>Release Archive</h3>
	<p>
		The releases linked below are mostly for historic interest - they're generally
		out of date and no longer maintained.
	</p>
	<ul>
$archive_list
	</ul>
</div>

</body></html>
FOOTER
