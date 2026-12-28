/**
 * Checks that the package built for this module has the same files as the working copy.
 *
 * release.json runs this task as the beforePublish hook, after the build and before anything
 * is published. The installed commandbox-release builds each release of this module. An
 * installed copy with a fault can change text in the package, such as the build token names in
 * models/PackageBuilder.cfc. This task stops the release when a packaged file differs.
 *
 * Run it by hand after `box release package`: box task run taskFile=tests/VerifyPackage.cfc
 */
component {

	function run(){
		var root = reReplace(
			reReplace( replace( getDirectoryFromPath( getCurrentTemplatePath() ), "\", "/", "all" ), "/+$", "" ),
			"/[^/]+$",
			""
		);
		var slug    = deserializeJSON( fileRead( root & "/box.json" ) ).slug;
		var staging = root & "/.tmp/" & slug & "/";
		if ( !directoryExists( staging ) ) {
			return error( "No package was found in #staging#. Build it first with: box release package" );
		}

		var changed = [];
		var checked = 0;
		for ( var path in directoryList( staging, true, "path" ) ) {
			if ( !fileExists( path ) ) {
				continue;
			}
			var relative = mid( replace( path, "\", "/", "all" ), len( staging ) + 1, len( path ) );
			// The build adds one marker file, named <slug>-<version>+<build ID>.
			if ( !find( "/", relative ) && left( relative, len( slug ) + 1 ) == slug & "-" ) {
				continue;
			}
			checked++;
			var source = root & "/" & relative;
			if ( !fileExists( source ) || hash( fileReadBinary( source ) ) != hash( fileReadBinary( path ) ) ) {
				changed.append( relative );
			}
		}

		if ( arrayLen( changed ) ) {
			return error(
				"The package differs from the working copy in: #arrayToList( changed, ", " )#. "
				& "The installed commandbox-release changed these files during the build. "
				& "Install this working copy: run box install with the path to this checkout and --force. Then open a new shell and release again."
			);
		}
		print.greenLine( "The #checked# packaged files match the working copy." ).toConsole();
	}
}
