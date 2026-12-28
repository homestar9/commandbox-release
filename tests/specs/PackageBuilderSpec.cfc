/** Checks how PackageBuilder combines ignore patterns. */
component extends="tests.support.BaseSpec" {

	function run(){
		describe( "PackageBuilder ignore patterns", function(){
			beforeEach( function(){
				fixtureRoot = createTempProject();
			} );

			afterEach( function(){
				deleteDirectory( fixtureRoot );
			} );

			it( "combines the module's own patterns with the box.json ignore list", function(){
				writeJSON( fixtureRoot & "/box.json", { name : "Sample", version : "1.0.0", ignore : [ "/tests/", " /docs/ ", "" ] } );
				writeJSON( fixtureRoot & "/release.json", { stagingDir : "build-staging", artifactsDir : "out" } );

				var patterns = builder().ignorePatterns();
				for ( var expected in [ ".git/", ".gitignore", ".npmignore", "/release.json", "/build-staging/", "/out/", "/coldbox/", "/modules/", "/testbox/", "/tests/", "/docs/" ] ) {
					expect( patterns ).toInclude( expected );
				}
				expect( patterns ).notToInclude( "" );
			} );

			it( "puts the box.json patterns after the dependency folders", function(){
				writeJSON( fixtureRoot & "/box.json", { name : "Sample", version : "1.0.0", ignore : [ "!/coldbox/" ] } );
				writeJSON( fixtureRoot & "/release.json", {} );

				var patterns = builder().ignorePatterns();
				expect( arrayFind( patterns, "!/coldbox/" ) ).toBeGT( arrayFind( patterns, "/coldbox/" ) );
			} );

			it( "works without an ignore list in box.json", function(){
				writeJSON( fixtureRoot & "/box.json", { name : "Sample", version : "1.0.0" } );
				writeJSON( fixtureRoot & "/release.json", {} );

				var patterns = arrayToList( builder().ignorePatterns() );
				expect( patterns ).toInclude( "/.tmp/" );
				expect( patterns ).toInclude( "/.artifacts/" );
				expect( patterns ).toInclude( ".gitignore" );
				expect( patterns ).toInclude( "/modules/" );
			} );
		} );

		describe( "PackageBuilder .env check", function(){
			beforeEach( function(){
				fixtureRoot = createTempProject();
				writeJSON( fixtureRoot & "/box.json", { name : "Sample", slug : "sample", version : "1.0.0" } );
				writeJSON( fixtureRoot & "/release.json", {} );
				buildDir = fixtureRoot & "/staged";
				directoryCreate( buildDir & "/config", true, true );
				fileWrite( buildDir & "/box.json", "{}" );
				packageBuilder = prepareMock( builder() );
				packageBuilder.$property( propertyName = "projectBuildDir", propertyScope = "variables", mock = buildDir );
				makePublic( packageBuilder, "verifyStaging" );
			} );

			afterEach( function(){
				deleteDirectory( fixtureRoot );
			} );

			it( "finds .env files at every depth and skips example files", function(){
				for ( var name in [ ".env", "config/.env.production", ".env.example", ".env.sample", "config/.env.template", ".env.dist", ".environment.cfm" ] ) {
					fileWrite( buildDir & "/" & name, "KEY=value" );
				}

				expect( packageBuilder.envFiles( buildDir ) ).toBe( [ ".env", "config/.env.production" ] );
			} );

			it( "stops the build when the package contains a .env file", function(){
				fileWrite( buildDir & "/.env.production", "DB_PASSWORD=secret" );

				expect( function(){
					packageBuilder.verifyStaging();
				} ).toThrow( type = "Release.Stop", regex = "The package contains \.env\.production\." );
			} );

			it( "names the install script that empties the ignore list when it stops for a .env file", function(){
				writeJSON( fixtureRoot & "/box.json", { "name" : "Sample", "slug" : "sample", "version" : "1.0.0", "scripts" : { "postInstall" : "package set ignore=[]" } } );
				fileWrite( buildDir & "/.env", "DB_PASSWORD=secret" );

				expect( function(){
					packageBuilder.verifyStaging();
				} ).toThrow( type = "Release.Stop", regex = "The box\.json postInstall script runs ""package set ignore""" );
			} );

			it( "allows .env.example", function(){
				fileWrite( buildDir & "/.env.example", "DB_PASSWORD=" );

				packageBuilder.verifyStaging();
			} );
		} );

		describe( "PackageBuilder build tokens", function(){
			beforeEach( function(){
				fixtureRoot = createTempProject();
				writeJSON( fixtureRoot & "/box.json", { name : "Sample", slug : "sample", version : "1.0.0" } );
				buildDir = fixtureRoot & "/staged";
				directoryCreate( buildDir & "/docs", true, true );
				lines = [];
			} );

			afterEach( function(){
				deleteDirectory( fixtureRoot );
			} );

			it( "replaces the tokens in box.json and ModuleConfig.cfc on the release branch", function(){
				fileWrite( buildDir & "/box.json", "{ ""version"" : ""#versionToken()#+#buildToken()#"" }" );
				fileWrite( buildDir & "/ModuleConfig.cfc", "this.version = ""#versionToken()#+#buildToken()#"";" );

				replaceTokens( {}, "main" );

				expect( fileRead( buildDir & "/box.json" ) ).toBe( "{ ""version"" : ""1.2.0+abc1234"" }" );
				expect( fileRead( buildDir & "/ModuleConfig.cfc" ) ).toBe( "this.version = ""1.2.0+abc1234"";" );
				expect( lines.toList( chr( 10 ) ) ).toInclude( "to: box.json, ModuleConfig.cfc" );
			} );

			it( "writes a snapshot marker on any other branch", function(){
				fileWrite( buildDir & "/ModuleConfig.cfc", "#versionToken()#+#buildToken()#" );

				replaceTokens( {}, "develop" );

				expect( fileRead( buildDir & "/ModuleConfig.cfc" ) ).toBe( "1.2.0-snapshot" );
			} );

			it( "leaves a token in any other file and warns about it", function(){
				fileWrite( buildDir & "/docs/guide.md", "Use #versionToken()# here." );

				replaceTokens( {}, "main" );

				var output = lines.toList( chr( 10 ) );
				expect( fileRead( buildDir & "/docs/guide.md" ) ).toBe( "Use #versionToken()# here." );
				expect( output ).toInclude( "No build tokens found" );
				expect( output ).toInclude( "tokenFiles does not list them: docs/guide.md" );
			} );

			it( "replaces tokens in the files that tokenFiles lists", function(){
				fileWrite( buildDir & "/docs/guide.md", versionToken() );
				fileWrite( buildDir & "/ModuleConfig.cfc", versionToken() );

				replaceTokens( { tokenFiles : [ "/docs/*.md" ] }, "main" );

				expect( fileRead( buildDir & "/docs/guide.md" ) ).toBe( "1.2.0" );
				expect( fileRead( buildDir & "/ModuleConfig.cfc" ) ).toBe( versionToken() );
			} );

			it( "replaces tokens in every file when tokenFiles is **", function(){
				fileWrite( buildDir & "/docs/guide.md", versionToken() );
				fileWrite( buildDir & "/notes.txt", buildToken() );

				replaceTokens( { tokenFiles : [ "**" ] }, "main" );

				expect( fileRead( buildDir & "/docs/guide.md" ) ).toBe( "1.2.0" );
				expect( fileRead( buildDir & "/notes.txt" ) ).toBe( "abc1234" );
				expect( lines.toList( chr( 10 ) ) ).notToInclude( "Warning" );
			} );

			it( "replaces nothing when tokenFiles is empty", function(){
				fileWrite( buildDir & "/ModuleConfig.cfc", versionToken() );

				replaceTokens( { tokenFiles : [] }, "main" );

				expect( fileRead( buildDir & "/ModuleConfig.cfc" ) ).toBe( versionToken() );
			} );

			it( "keeps every byte outside a token", function(){
				// Every byte value, with a UTF-8 BOM first. Neither is valid as one text encoding.
				var before = [ 239, 187, 191 ];
				for ( var value = 0; value <= 255; value++ ) {
					before.append( value );
				}
				var after = [ 13, 10, 255, 254 ];
				fileWrite( buildDir & "/ModuleConfig.cfc", bytes( before, versionToken(), after ) );
				var untouched = bytes( before, "no token", after );
				fileWrite( buildDir & "/box.json", untouched );

				replaceTokens( {}, "main" );

				expect( hash( fileReadBinary( buildDir & "/ModuleConfig.cfc" ) ) ).toBe( hash( bytes( before, "1.2.0", after ) ) );
				expect( hash( fileReadBinary( buildDir & "/box.json" ) ) ).toBe( hash( untouched ) );
			} );

			it( "replaces a token in a large program file quickly", function(){
				// Byte 223 is common in program files, and it made the old search very slow.
				var data = repeatString( chr( 223 ), 200000 );
				fileWrite( buildDir & "/helper.bin", charsetDecode( data & versionToken(), "iso-8859-1" ) );
				var start = getTickCount();

				replaceTokens( { tokenFiles : [ "**" ] }, "main" );

				expect( getTickCount() - start ).toBeLT( 5000 );
				expect( hash( fileReadBinary( buildDir & "/helper.bin" ) ) ).toBe( hash( charsetDecode( data & "1.2.0", "iso-8859-1" ) ) );
			} );
		} );

		describe( "PackageBuilder building this module", function(){
			beforeEach( function(){
				fixtureRoot = createTempProject();
			} );

			afterEach( function(){
				deleteDirectory( fixtureRoot );
			} );

			it( "packages its own files without changing them", function(){
				for ( var name in [ "box.json", "release.json", "ModuleConfig.cfc", "README.md", "CHANGELOG.md", "LICENSE" ] ) {
					fileCopy( repoRoot() & "/" & name, fixtureRoot & "/" & name );
				}
				for ( var folder in [ "models", "commands", "templates" ] ) {
					directoryCopy( repoRoot() & "/" & folder, fixtureRoot & "/" & folder, true );
				}

				builder().buildSource( projectName = "commandbox-release", version = "9.9.9", buildID = "abc1234", branch = "master" );

				var staging = fixtureRoot & "/.tmp/commandbox-release/";
				var checked = 0;
				for ( var path in directoryList( staging, true, "path" ) ) {
					var relative = mid( replace( path, "\", "/", "all" ), len( staging ) + 1, len( path ) );
					if ( !fileExists( path ) || relative == "commandbox-release-9.9.9+abc1234" ) {
						continue;
					}
					expect( hash( fileReadBinary( path ) ) ).toBe( hash( fileReadBinary( fixtureRoot & "/" & relative ) ), relative & " changed in the package" );
					checked++;
				}
				expect( checked ).toBeGT( 30 );
				// The README shows the token text to users, so the package must keep it.
				expect( fileRead( staging & "README.md" ) ).toInclude( versionToken() );
				expect( fileRead( staging & "README.md" ) ).toInclude( buildToken() );
			} );
		} );

		describe( "PackageBuilder package check", function(){
			beforeEach( function(){
				fixtureRoot = createTempProject();
				writeJSON( fixtureRoot & "/box.json", { name : "Sample", slug : "sample", version : "1.0.0" } );
				writeJSON( fixtureRoot & "/release.json", {} );
				directoryCreate( fixtureRoot & "/lib", true, true );
				directoryCreate( fixtureRoot & "/empty", true, true );
				fileWrite( fixtureRoot & "/ModuleConfig.cfc", "this.version = ""#versionToken()#+#buildToken()#"";" );
				fileWrite( fixtureRoot & "/lib/notes.txt", "Use #versionToken()# here." );
				fileWrite( fixtureRoot & "/lib/caf#chr( 233 )#.txt", "caf#chr( 233 )#", "utf-8" );
				fileWrite( fixtureRoot & "/lib/blank.txt", "" );
				staging = fixtureRoot & "/.tmp/sample/";
				zipPath = fixtureRoot & "/.artifacts/sample/1.2.0/sample-1.2.0.zip";
			} );

			afterEach( function(){
				deleteDirectory( fixtureRoot );
			} );

			it( "passes when the packaged files match the project, apart from the tokenFiles files", function(){
				buildSample( builder() );

				expect( fileExists( zipPath ) ).toBeTrue();
				expect( fileRead( staging & "ModuleConfig.cfc" ) ).toBe( "this.version = ""1.2.0+abc1234"";" );
				expect( fileRead( staging & "lib/notes.txt" ) ).toBe( "Use #versionToken()# here." );
			} );

			it( "names a packaged file that differs from the project file", function(){
				var packageBuilder = prepareMock( builder() );
				buildSample( packageBuilder );
				makePublic( packageBuilder, "verifyZip" );
				// The same length, so only the CRC-32 can find the change.
				fileWrite( fixtureRoot & "/lib/notes.txt", "Got #versionToken()# here." );

				expect( function(){
					packageBuilder.verifyZip( zipPath );
				} ).toThrow( type = "Release.Stop", regex = "These packaged files differ from the project: lib/notes\.txt\." );
			} );

			it( "names a packaged file that the project does not have", function(){
				var packageBuilder = prepareMock( builder() );
				buildSample( packageBuilder );
				makePublic( packageBuilder, "verifyZip" );
				fileDelete( fixtureRoot & "/lib/blank.txt" );

				expect( function(){
					packageBuilder.verifyZip( zipPath );
				} ).toThrow( type = "Release.Stop", regex = "differ from the project: lib/blank\.txt\." );
			} );

			it( "names a file that is missing from the zip", function(){
				var packageBuilder = prepareMock( builder() );
				buildSample( packageBuilder );
				makePublic( packageBuilder, "verifyZip" );
				fileWrite( staging & "lib/late.txt", "added after the zip" );

				expect( function(){
					packageBuilder.verifyZip( zipPath );
				} ).toThrow( type = "Release.Stop", regex = "The zip is incomplete\. It lacks: lib/late\.txt\." );
			} );

			it( "names a zip file that the temporary folder does not have", function(){
				var packageBuilder = prepareMock( builder() );
				buildSample( packageBuilder );
				makePublic( packageBuilder, "verifyZip" );
				fileDelete( staging & "lib/blank.txt" );

				expect( function(){
					packageBuilder.verifyZip( zipPath );
				} ).toThrow( type = "Release.Stop", regex = "does not have: lib/blank\.txt\." );
			} );
		} );

		describe( "PackageBuilder tests step", function(){
			beforeEach( function(){
				fixtureRoot = createTempProject();
				writeJSON( fixtureRoot & "/box.json", { name : "Sample", slug : "sample", version : "1.0.0" } );
				writeJSON( fixtureRoot & "/release.json", {} );
				lines         = [];
				packageBuilder = prepareMock( builder() );
				packageBuilder.$( "prepare" );
				packageBuilder.$( "fillDefaults" );
				packageBuilder.$( "buildSource" );
				packageBuilder.$( "buildChecksums" );
				packageBuilder.$( "service" );
				packageBuilder.$property( propertyName = "print", propertyScope = "variables", mock = createRecordingPrinter( lines ) );
				var fileSystemUtil = createStub();
				fileSystemUtil.$( "createMapping" );
				packageBuilder.$property( propertyName = "fileSystemUtil", propertyScope = "variables", mock = fileSystemUtil );
				packageBuilder.$property( propertyName = "exportsDir", propertyScope = "variables", mock = fixtureRoot & "/exports" );
			} );

			afterEach( function(){
				deleteDirectory( fixtureRoot );
			} );

			it( "says which branch passed the tests instead of warning", function(){
				packageBuilder.run( projectName = "sample", version = "1.1.0", testedOn = "release/1.1.0" );

				var output = lines.toList( chr( 10 ) );
				expect( output ).toInclude( "The tests passed on release/1.1.0" );
				expect( output ).notToInclude( "WARNING" );
				expect( packageBuilder.$count( "service" ) ).toBe( 0 );
			} );

			it( "still warns when skipTests is set", function(){
				packageBuilder.run( projectName = "sample", version = "1.1.0", skipTests = true );

				expect( lines.toList( chr( 10 ) ) ).toInclude( "WARNING: This build skipped the tests (requested with skipTests)." );
			} );
		} );
	}

	private any function builder(){
		return model( "PackageBuilder" ).forProject( model( "ProjectConfig" ).load( fixtureRoot ) );
	}

	/** Builds the sample fixture as version 1.2.0 on the release branch. */
	private void function buildSample( required any packageBuilder ){
		arguments.packageBuilder.buildSource( projectName = "sample", version = "1.2.0", buildID = "abc1234", branch = "main" );
	}

	// The token text is built from parts so that no build can replace it in this file.
	private string function versionToken(){
		return "@build." & "version@";
	}

	private string function buildToken(){
		return "@build." & "number@";
	}

	/** Runs the token step on the staged folder for version 1.2.0 and build ID abc1234. */
	private void function replaceTokens( required struct settings, required string branch ){
		writeJSON( fixtureRoot & "/release.json", arguments.settings );
		var packageBuilder = prepareMock( builder() );
		packageBuilder.$property( propertyName = "projectBuildDir", propertyScope = "variables", mock = buildDir );
		packageBuilder.$property( propertyName = "print", propertyScope = "variables", mock = createRecordingPrinter( lines ) );
		makePublic( packageBuilder, "replaceBuildTokens" );
		packageBuilder.replaceBuildTokens( version = "1.2.0", buildID = "abc1234", branch = arguments.branch );
	}

	/** Returns binary data: the first byte values, then the text, then the last byte values. */
	private binary function bytes( required array first, required string text, required array last ){
		var stream = createObject( "java", "java.io.ByteArrayOutputStream" ).init();
		for ( var value in arguments.first ) {
			stream.write( javacast( "int", value ) );
		}
		var textBytes = charsetDecode( arguments.text, "iso-8859-1" );
		stream.write( textBytes, 0, arrayLen( textBytes ) );
		for ( var value in arguments.last ) {
			stream.write( javacast( "int", value ) );
		}
		return stream.toByteArray();
	}

	/** Returns a print buffer stub that saves every printed line in the lines array. */
	private any function createRecordingPrinter( required array lines ){
		var printer  = createStub();
		var recorded = arguments.lines;
		for ( var method in [ "line", "blueLine", "greenLine", "yellowLine", "boldYellowLine", "boldMagentaLine" ] ) {
			printer.$( method = method, callback = function( text = "" ){
				recorded.append( arguments.text );
				return printer;
			} );
		}
		printer.$( "toConsole", printer );
		return printer;
	}
}
