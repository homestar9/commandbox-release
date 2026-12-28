/**
 * Builds and checks a package before publishing.
 *
 * `box release package` runs tests and copies package files to an empty temporary folder.
 * It replaces the build tokens in the tokenFiles files, creates a zip, compares the zip with
 * the project files, and writes checksum files.
 *
 * The box.json ignore list decides which project files stay out. ForgeBox uses the same list.
 * This keeps the GitHub zip and ForgeBox package in sync. The package also leaves out coldbox/,
 * modules/, and testbox/, because `box install` creates them.
 *
 * It writes build files under .artifacts/<slug>/<version>/. Use `--skipTests` only when the
 * same source code already passed the tests. Project settings come from release.json.
 */
component extends="commandbox-release.models.BaseService" {

	// Warn when the zip is larger than 50 MB. Uploads, media, and build output included in the
	// package can make the zip large. Add folders the package does not need to the box.json
	// ignore list.
	variables.largePackageBytes = 50 * 1024 * 1024;

	// `box install` creates these folders, so the package leaves them out. A box.json ignore
	// pattern such as "!/coldbox/" keeps one. An app keeps its own modules in modules_app/.
	variables.dependencyFolders = [ "/coldbox/", "/modules/", "/testbox/" ];

	// Settings files such as .env.example list setting names without real values. The package
	// may include them. Any other .env file can hold passwords and keys.
	variables.envExampleNames = [ ".env.example", ".env.sample", ".env.template", ".env.dist" ];

	/**
	 * Stores the project and its temporary and artifact folder paths. It does not change either
	 * folder until the first build step runs.
	 */
	function forProject( required any config ){
		super.forProject( arguments.config );
		variables.stagingRoot  = variables.root & "/" & variables.settings.stagingDir;
		variables.artifactsDir = variables.root & "/" & variables.settings.artifactsDir;
		variables.prepared     = false;
		return this;
	}

	/**
	 * Runs tests, builds the package, and writes checksum files.
	 *
	 * @projectName The package folder and zip filename. The default is the box.json slug.
	 * @version     The version to build. The default is the box.json version.
	 * @buildID     The build ID. The default is the short Git commit hash.
	 * @branch      The branch to build. The default is the current branch.
	 * @skipTests   Skips tests for this run and prints a warning. Use it only after this version
	 *              has passed its tests.
	 * @testedOn    The branch where these files already passed the tests. The build does not run
	 *              them again.
	 */
	function run(
		string projectName = "",
		string version     = "",
		string buildID     = "",
		string branch      = "",
		boolean skipTests  = false,
		string testedOn    = ""
	){
		prepare();
		fillDefaults( arguments );

		if ( len( arguments.testedOn ) ) {
			print
				.line()
				.greenLine( "The tests passed on #arguments.testedOn#. This build does not run them again." )
				.line()
				.toConsole();
		} else if ( arguments.skipTests || !variables.settings.runTests ) {
			var reason = arguments.skipTests ? "requested with skipTests" : "disabled in release.json";
			print
				.line()
				.boldYellowLine( "WARNING: This build skipped the tests (#reason#)." )
				.yellowLine( "This build did not test the package." )
				.line()
				.toConsole();
		} else {
			service( "TestRunner" ).runOnce();
		}

		// Add a mapping so build steps can load components from the project.
		variables.fileSystemUtil.createMapping( arguments.projectName, variables.root );

		buildSource( argumentCollection = arguments );
		buildChecksums();

		print.line().boldMagentaLine( "Build complete. Package files are in #variables.exportsDir#" ).toConsole();
	}

	/**
	 * Creates and checks the source package without running tests.
	 *
	 * @projectName The package folder and zip filename.
	 * @version     The version to build.
	 * @buildID     The build ID.
	 * @branch      The branch to build.
	 * @skipTests   Allows this function to accept the same arguments as run().
	 */
	function buildSource(
		string projectName = "",
		string version     = "",
		string buildID     = "",
		string branch      = "",
		boolean skipTests  = false
	){
		prepare();
		fillDefaults( arguments );

		print
			.line()
			.boldMagentaLine(
				"Building #arguments.projectName# #arguments.version#+#arguments.buildID# from branch #arguments.branch#."
			)
			.toConsole();

		ensureExportDir( arguments.projectName, arguments.version );

		variables.projectBuildDir = variables.stagingRoot & "/#arguments.projectName#";
		directoryCreate( variables.projectBuildDir, true, true );

		copySourceToStaging();
		verifyStaging();
		writeBuildMarker( argumentCollection = arguments );
		replaceBuildTokens( argumentCollection = arguments );

		var zipPath = createPackageZip( arguments.projectName, arguments.version );
		verifyZip( zipPath );
		copyPackageManifest();
	}

	/**
	 * Returns the patterns used to leave files out of the package. The module always leaves
	 * out Git data, its temporary and artifact folders, release.json, and the folders that
	 * `box install` creates. It also uses the ignore list in box.json. The box.json patterns
	 * come last, so a pattern such as "!/coldbox/" keeps a folder the module leaves out.
	 *
	 * Never copy .gitignore. CommandBox reads .gitignore in the folder it publishes. If we
	 * copied that file, ForgeBox could leave out files that are still in the GitHub zip. We also
	 * do not use the project's .gitignore to choose package files.
	 */
	array function ignorePatterns(){
		var patterns = [
			".git/",
			".gitignore",
			".npmignore",
			"/release.json",
			".*.swp",
			"._*",
			".DS_Store",
			".hg/",
			".svn/"
		];
		for ( var folder in [ variables.settings.stagingDir, variables.settings.artifactsDir ] ) {
			var cleanFolder = reReplace( replace( folder, "\", "/", "all" ), "^/+|/+$", "", "all" );
			if ( len( cleanFolder ) ) {
				patterns.append( "/" & cleanFolder & "/" );
			}
		}
		patterns.append( variables.dependencyFolders, true );
		patterns.append( variables.config.packageIgnores(), true );
		return patterns;
	}

	// BUILD STEPS

	/** Empties and creates the temporary and artifact folders once for each build. */
	private void function prepare(){
		if ( variables.prepared ) {
			return;
		}
		for ( var directoryPath in [ variables.stagingRoot, variables.artifactsDir ] ) {
			if ( directoryExists( directoryPath ) ) {
				directoryDelete( directoryPath, true );
			}
			directoryCreate( directoryPath, true, true );
		}
		configureColdBoxMapping();
		variables.prepared = true;
	}

	private void function configureColdBoxMapping(){
		if ( !len( trim( variables.settings.coldboxMapping ) ) ) {
			return;
		}

		var coldboxPath = variables.root & "/" & variables.settings.coldboxMapping;
		if ( directoryExists( coldboxPath ) ) {
			variables.fileSystemUtil.createMapping( "coldbox", coldboxPath );
		}
	}

	private void function copySourceToStaging(){
		print.blueLine( "Copying the shipped files to the temporary build folder..." ).toConsole();
		copy( variables.root, variables.projectBuildDir );

		// List the dependency folders the project has but the package leaves out. A folder that a
		// box.json pattern keeps is in the temporary folder, so it is not listed.
		var leftOut = [];
		for ( var folder in variables.dependencyFolders ) {
			var name = replace( folder, "/", "", "all" );
			if ( directoryExists( variables.root & "/" & name ) && !directoryExists( variables.projectBuildDir & "/" & name ) ) {
				leftOut.append( name & "/" );
			}
		}
		if ( arrayLen( leftOut ) ) {
			print.greenLine( "  leave out #arrayToList( leftOut, ", " )# (box install creates them)" ).toConsole();
		}
	}

	private void function writeBuildMarker(
		required string projectName,
		required string version,
		required string buildID
	){
		variables.buildMarkerName = "#arguments.projectName#-#arguments.version#+#arguments.buildID#";
		fileWrite(
			"#variables.projectBuildDir#/#variables.buildMarkerName#",
			"Built from commit #arguments.buildID# at #dateTimeFormat( now(), "full" )#"
		);
	}

	/**
	 * Replaces the version token and the build token in the staged files that tokenFiles lists.
	 * It warns about any other staged file that contains a token and leaves that file unchanged.
	 */
	private void function replaceBuildTokens(
		required string version,
		required string buildID,
		required string branch
	){
		// Production builds and prerelease builds on a prerelease branch get the build ID. Any
		// other branch gets a snapshot marker.
		var onPublishBranch = variables.config.publishBranchFor( arguments.version, arguments.branch ) == arguments.branch;
		var tokens          = variables.wirebox.getInstance( "BuildTokenService@commandbox-release" );

		var base  = stagingBase();
		var files = stagedFiles();
		print.blueLine( "Checking #arrayLen( files )# files for build tokens..." ).toConsole();

		var selected = tokenFilePaths();
		var changed  = [];
		var unlisted = [];

		for ( var relative in files ) {
			// ISO-8859-1 maps each byte to one character, so every byte outside a token stays the
			// same. fileRead() is not used, because it changes the charset when it finds a BOM.
			var original = charsetEncode( fileReadBinary( base & relative ), "iso-8859-1" );
			if ( !tokens.hasToken( original ) ) {
				continue;
			}
			if ( !structKeyExists( selected, lCase( relative ) ) ) {
				unlisted.append( relative );
				continue;
			}
			var updated = tokens.replaceTokens( original, arguments.version, arguments.buildID, onPublishBranch );
			if ( compare( updated, original ) != 0 ) {
				fileWrite( base & relative, charsetDecode( updated, "iso-8859-1" ) );
				changed.append( relative );
			}
		}

		changed.sort( "textnocase" );
		unlisted.sort( "textnocase" );
		if ( arrayLen( changed ) ) {
			var buildText = tokens.buildText( arguments.buildID, onPublishBranch );
			print.greenLine( "Added version #arguments.version# and build ID #buildText# to: #shortList( changed )#" ).toConsole();
		} else {
			print.greenLine( "No build tokens found in the tokenFiles files." ).toConsole();
		}
		if ( arrayLen( unlisted ) ) {
			print
				.yellowLine( "Warning: These files contain a build token, but tokenFiles does not list them: #shortList( unlisted )#" )
				.yellowLine( "  The files were not changed. Add a file to tokenFiles in release.json to replace its tokens." )
				.toConsole();
		}
	}

	/**
	 * Returns the staged files that match the tokenFiles patterns. Each key is a lower-case path
	 * relative to the staging folder.
	 */
	private struct function tokenFilePaths(){
		var selected = {};
		if ( !arrayLen( variables.settings.tokenFiles ) ) {
			return selected;
		}
		var base    = stagingBase();
		var matches = variables.wirebox.getInstance( "globber" )
			.inDirectory( base )
			.setPattern( variables.settings.tokenFiles )
			.loose()
			.asArray()
			.matches();
		for ( var match in matches ) {
			var relative = mid( replace( match, "\", "/", "all" ), len( base ) + 1, len( match ) );
			selected[ lCase( relative ) ] = true;
		}
		return selected;
	}

	/** Returns the staging folder path with forward slashes and one slash at the end. */
	private string function stagingBase(){
		return reReplace( replace( variables.projectBuildDir, "\", "/", "all" ), "/+$", "" ) & "/";
	}

	/** Returns the files in the staging folder, as paths relative to that folder. */
	private array function stagedFiles(){
		var base  = stagingBase();
		var files = [];
		for ( var path in directoryList( base, true, "path" ) ) {
			if ( fileExists( path ) ) {
				files.append( mid( replace( path, "\", "/", "all" ), len( base ) + 1, len( path ) ) );
			}
		}
		return files;
	}

	/** Returns the first 20 names as a list, followed by "and N more" when there are more. */
	private string function shortList( required array names ){
		if ( arrayLen( arguments.names ) <= 20 ) {
			return arrayToList( arguments.names, ", " );
		}
		return arrayToList( arraySlice( arguments.names, 1, 20 ), ", " ) & ", and #arrayLen( arguments.names ) - 20# more";
	}

	private string function createPackageZip( required string projectName, required string version ){
		var zipPath = "#variables.exportsDir#/#arguments.projectName#-#arguments.version#.zip";
		print.greenLine( "Creating zip file #zipPath#" ).toConsole();
		cfzip(
			action    = "zip",
			file      = zipPath,
			source    = variables.projectBuildDir,
			overwrite = true,
			recurse   = true
		);
		return zipPath;
	}

	private void function copyPackageManifest(){
		// Copy box.json next to the zip so people can read package details without opening it.
		fileCopy( "#variables.projectBuildDir#/box.json", variables.exportsDir );
	}

	// SHARED HELPERS

	/**
	 * Fills blank arguments with project values. The slug and version come from box.json. The
	 * branch and commit come from Git. Both public entry points use these same defaults.
	 */
	private void function fillDefaults( required struct args ){
		if ( !len( trim( arguments.args.projectName ?: "" ) ) ) {
			arguments.args.projectName = variables.config.slug();
		}
		if ( !len( trim( arguments.args.version ?: "" ) ) ) {
			arguments.args.version = variables.config.version();
		}
		if ( !len( trim( arguments.args.branch ?: "" ) ) ) {
			arguments.args.branch = getCurrentBranch();
		}
		if ( !len( trim( arguments.args.buildID ?: "" ) ) ) {
			arguments.args.buildID = getCurrentCommit();
		}
	}

	/**
	 * Returns the current branch. It returns the release branch from release.json for a detached
	 * checkout, or when Git cannot read the folder, such as a source copy without Git data.
	 */
	private string function getCurrentBranch(){
		try {
			var branch = repository().currentBranch();
			return branch == "HEAD" ? variables.settings.branch : branch;
		} catch ( "Release.Git" exception ) {
			return variables.settings.branch;
		}
	}

	/**
	 * Returns the short commit hash. It returns "nocommit" when Git cannot read a commit.
	 */
	private string function getCurrentCommit(){
		try {
			return left( repository().headCommit(), 7 );
		} catch ( "Release.Git" exception ) {
			return "nocommit";
		}
	}

	/**
	 * Writes SHA-512 and MD5 files next to the zip. These checksums can show whether a download
	 * changed or became damaged.
	 */
	private function buildChecksums(){
		print.greenLine( "Writing checksum files" ).toConsole();
		command( "checksum" )
			.params(
				path      = "#variables.exportsDir#/*.zip",
				algorithm = "SHA-512",
				extension = "sha512",
				write     = true
			)
			.run();
		command( "checksum" )
			.params(
				path      = "#variables.exportsDir#/*.zip",
				algorithm = "md5",
				extension = "md5",
				write     = true
			)
			.run();
	}

	/**
	 * Returns the .env files in a folder and its subfolders, as paths relative to that folder.
	 * A .env file holds settings such as passwords and keys. Example files, such as
	 * .env.example, are not returned.
	 *
	 * @folder The folder to search.
	 */
	array function envFiles( required string folder ){
		var base  = reReplace( replace( arguments.folder, "\", "/", "all" ), "/+$", "" );
		var found = [];
		for ( var path in directoryList( base, true, "path" ) ) {
			var name = lCase( getFileFromPath( path ) );
			if (
				( name == ".env" || left( name, 5 ) == ".env." )
				&& !arrayFind( variables.envExampleNames, name )
				&& fileExists( path )
			) {
				found.append( mid( replace( path, "\", "/", "all" ), len( base ) + 2, len( path ) ) );
			}
		}
		found.sort( "textnocase" );
		return found;
	}

	/**
	 * Stops when a box.json ignore rule leaves out a required file, or when the package
	 * contains a .env file. This check runs before publishing.
	 */
	private function verifyStaging(){
		var missing = [];
		if ( !fileExists( variables.projectBuildDir & "/box.json" ) ) {
			missing.append( "box.json" );
		}
		if (
			fileExists( variables.root & "/ModuleConfig.cfc" )
			&& !fileExists( variables.projectBuildDir & "/ModuleConfig.cfc" )
		) {
			missing.append( "ModuleConfig.cfc" );
		}
		if ( arrayLen( missing ) ) {
			return stop(
				"The package is missing #arrayToList( missing, ", " )#. The box.json ignore list excludes a required file. "
				& "Remove that pattern from the ignore list, then build again."
			);
		}
		if ( fileExists( variables.projectBuildDir & "/.gitignore" ) ) {
			return stop( "The temporary build folder contains .gitignore. This is a commandbox-release bug because .gitignore must stay out of the package." );
		}
		var settingsFiles = envFiles( variables.projectBuildDir );
		if ( arrayLen( settingsFiles ) ) {
			// A script that empties the ignore list would remove the pattern again, so name it.
			var cause = "";
			for ( var script in ignoreClearingScripts() ) {
				cause &= " " & ignoreClearingProblem( script ) & " " & ignoreClearingFix( script );
			}
			return stop(
				"The package contains #arrayToList( settingsFiles, ", " )#. A .env file can hold passwords and keys. "
				& "Add ""**/.env*"" to the box.json ignore list. To keep an example file, also add ""!/.env.example""."
				& cause
			);
		}
	}

	/**
	 * Stops the build when the zip does not hold the same files as the temporary folder, or when
	 * a packaged file differs from the project file. The message names the files.
	 *
	 * The check compares the size and CRC-32 that the zip stores for each file with the project
	 * file. The build writes the build marker and may replace tokens in the tokenFiles files, so
	 * those are compared with the temporary folder instead. A token step that changes any other
	 * file stops the build here. CRC-32 finds accidental changes. It does not stop an attacker.
	 *
	 * Warns when the zip is larger than 50 MB or contains node_modules, the folder for Node.js
	 * dependencies. These warnings do not stop the build. A package may need those files.
	 */
	private function verifyZip( required string zipPath ){
		print.blueLine( "Comparing the zip with the project files..." ).toConsole();
		cfzip( action = "list", file = arguments.zipPath, name = "local.zipEntries" );

		var base   = stagingBase();
		var staged = {};
		for ( var relative in stagedFiles() ) {
			staged[ relative ] = true;
		}

		// The files that the build itself writes. Each key is a lower-case relative path.
		var builtFiles = tokenFilePaths();
		if ( len( variables.buildMarkerName ?: "" ) ) {
			builtFiles[ lCase( variables.buildMarkerName ) ] = true;
		}

		// A zip also lists folder entries. Check only file entries.
		var zipped         = {};
		var extra          = [];
		var different      = [];
		var hasNodeModules = false;
		for ( var row in local.zipEntries ) {
			var name = replace( row.name, "\", "/", "all" );
			if ( reFind( "(^|/)node_modules(/|$)", name ) ) {
				hasNodeModules = true;
			}
			if ( row.type != "file" ) {
				continue;
			}
			zipped[ name ] = true;
			if ( !structKeyExists( staged, name ) ) {
				extra.append( name );
				continue;
			}
			var expected = structKeyExists( builtFiles, lCase( name ) ) ? base & name : variables.root & "/" & name;
			if (
				!fileExists( expected )
				|| getFileInfo( expected ).size != row.size
				|| crcOf( expected ) != row.crc
			) {
				different.append( name );
			}
		}

		var missing = [];
		for ( var name in staged ) {
			if ( !structKeyExists( zipped, name ) ) {
				missing.append( name );
			}
		}
		missing.sort( "textnocase" );
		extra.sort( "textnocase" );
		different.sort( "textnocase" );

		if ( arrayLen( missing ) ) {
			return stop( "The zip is incomplete. It lacks: #shortList( missing )#. Temporary folder: #variables.projectBuildDir#" );
		}
		if ( arrayLen( extra ) ) {
			return stop( "The zip has files that the temporary folder does not have: #shortList( extra )#. Temporary folder: #variables.projectBuildDir#" );
		}
		if ( arrayLen( different ) ) {
			return stop(
				"These packaged files differ from the project: #shortList( different )#. "
				& "The build changed them, or they changed while the build ran. Build again. "
				& "To leave a file out, add it to the box.json ignore list. "
				& "To let the build replace tokens in a file, add it to tokenFiles in release.json."
			);
		}

		var zippedCount = structCount( zipped );
		var zipBytes    = getFileInfo( arguments.zipPath ).size;
		var zipSize     = numberFormat( zipBytes / 1048576, "0.0" ) & " MB";
		print.greenLine( "Zip check passed (#zipSize#). The #zippedCount# packaged files match the project." ).toConsole();

		if ( hasNodeModules ) {
			print
				.yellowLine( "Warning: The package contains node_modules, a folder for Node.js dependencies." )
				.yellowLine( "  Add /node_modules/ to the box.json ignore list, or run: box release init --yes" )
				.toConsole();
		}
		if ( zipBytes > variables.largePackageBytes ) {
			print
				.yellowLine( "Warning: The package is #zipSize#, which is over the 50 MB warning limit." )
				.yellowLine( "  Add large folders your package does not need to the box.json ignore list. To add the recommended patterns, run: box release init --yes" )
				.toConsole();
		}
	}

	/** Returns the CRC-32 of a file, the same value a zip stores for it. */
	private numeric function crcOf( required string path ){
		var crc = createObject( "java", "java.util.zip.CRC32" ).init();
		crc.update( fileReadBinary( arguments.path ) );
		return crc.getValue();
	}

	/**
	 * Copies files to the temporary folder unless ignorePatterns() excludes them. CommandBox's
	 * globber matches paths with the same rules ForgeBox uses for box.json ignore. This function
	 * copies the files itself so it can list them. It also compares Windows drive letters
	 * without case, since a different letter case would break the relative paths.
	 */
	private function copy( required string src, required string target ){
		var sourceRoot = replace( arguments.src, "\", "/", "all" );
		sourceRoot     = reReplace( sourceRoot, "/+$", "" ) & "/";
		var targetRoot = reReplace( replace( arguments.target, "\", "/", "all" ), "/+$", "" ) & "/";

		var matches = variables.wirebox.getInstance( "globber" )
			.inDirectory( sourceRoot )
			.setExcludePattern( ignorePatterns() )
			.loose()
			.asQuery()
			.matches();

		var topLevel = {};
		var folders  = [];
		var files    = [];

		for ( var index = 1; index <= matches.recordCount; index++ ) {
			var directory = reReplace( replace( matches.directory[ index ], "\", "/", "all" ), "/+$", "" );
			var fullPath  = directory & "/" & matches.name[ index ];
			if ( compareNoCase( left( fullPath, len( sourceRoot ) ), sourceRoot ) != 0 ) {
				return stop( "The build could not map #fullPath# inside #sourceRoot#. The temporary folder was not filled." );
			}
			var relative = mid( fullPath, len( sourceRoot ) + 1, len( fullPath ) );
			if ( !len( relative ) ) {
				continue;
			}
			var isFolder = lCase( matches.type[ index ] ) == "dir";
			if ( isFolder ) {
				folders.append( relative );
			} else {
				files.append( { "source" : fullPath, "relative" : relative } );
			}
			var first = listFirst( relative, "/" );
			if ( !structKeyExists( topLevel, first ) ) {
				topLevel[ first ] = isFolder || find( "/", relative ) ? "folder" : "file";
			}
		}

		// Create folders first to keep empty folders and give every copied file a destination.
		folders.sort( "textnocase" );
		for ( var folder in folders ) {
			directoryCreate( targetRoot & folder, true, true );
		}
		for ( var file in files ) {
			var destination = targetRoot & file.relative;
			var parent      = getDirectoryFromPath( destination );
			if ( !directoryExists( parent ) ) {
				directoryCreate( parent, true, true );
			}
			fileCopy( file.source, destination );
		}

		var names = structKeyArray( topLevel );
		names.sort( "textnocase" );
		for ( var name in names ) {
			if ( topLevel[ name ] == "folder" ) {
				print.greenLine( "  copy folder #name#/" ).toConsole();
			} else {
				print.blueLine( "  copy #name#" ).toConsole();
			}
		}
	}

	/**
	 * Creates .artifacts/<name>/<version>/ and stores its path for the current build.
	 */
	private function ensureExportDir( required string projectName, required string version ){
		if ( structKeyExists( variables, "exportsDir" ) && directoryExists( variables.exportsDir ) ) {
			return;
		}
		variables.exportsDir = variables.artifactsDir & "/#arguments.projectName#/#arguments.version#";
		directoryCreate( variables.exportsDir, true, true );
	}
}
