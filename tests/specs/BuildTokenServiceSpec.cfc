/** Checks how BuildTokenService finds and replaces the build tokens in text. */
component extends="tests.support.BaseSpec" {

	function run(){
		describe( "BuildTokenService", function(){
			beforeEach( function(){
				tokens = model( "BuildTokenService" );
			} );

			it( "finds either token in upper or lower case", function(){
				expect( tokens.hasToken( "version: #versionToken()#" ) ).toBeTrue();
				expect( tokens.hasToken( "build: #buildToken()#" ) ).toBeTrue();
				expect( tokens.hasToken( uCase( versionToken() ) ) ).toBeTrue();
				expect( tokens.hasToken( "@Build.Number@" ) ).toBeTrue();
			} );

			it( "finds no token in other text", function(){
				expect( tokens.hasToken( "" ) ).toBeFalse();
				expect( tokens.hasToken( "@build.other@ and build.version" ) ).toBeFalse();
			} );

			it( "writes the version and the build ID on the publish branch", function(){
				var text = "#versionToken()#+#buildToken()# and #uCase( buildToken() )#";

				expect( tokens.replaceTokens( text, "1.2.0", "abc1234", true ) ).toBe( "1.2.0+abc1234 and abc1234" );
				expect( tokens.buildText( "abc1234", true ) ).toBe( "abc1234" );
			} );

			it( "writes a snapshot marker on any other branch", function(){
				expect( tokens.replaceTokens( "#versionToken()#+#buildToken()#", "1.2.0", "abc1234", false ) ).toBe( "1.2.0-snapshot" );
				expect( tokens.buildText( "abc1234", false ) ).toBe( "-snapshot" );
			} );

			it( "leaves a build token without a plus sign on any other branch", function(){
				expect( tokens.replaceTokens( "build #buildToken()#", "1.2.0", "abc1234", false ) ).toBe( "build #buildToken()#" );
			} );

			it( "writes a version or build ID with $ and \ as it is", function(){
				expect( tokens.replaceTokens( "#versionToken()#+#buildToken()#", "1.2.0-$1", "a\b$0", true ) ).toBe( "1.2.0-$1+a\b$0" );
			} );

			it( "leaves text without a token unchanged", function(){
				var text = "No token here. " & chr( 223 ) & chr( 255 ) & chr( 0 );

				expect( compare( tokens.replaceTokens( text, "1.2.0", "abc1234", true ), text ) ).toBe( 0 );
			} );

			it( "searches and replaces program data quickly", function(){
				// Byte 223 is common in program files. findNoCase() needs more than 20 seconds for
				// this text, because Java copies the text again for each byte 223.
				var data  = repeatString( chr( 223 ), 200000 );
				var start = getTickCount();

				expect( tokens.hasToken( data ) ).toBeFalse();
				expect( tokens.hasToken( data & versionToken() ) ).toBeTrue();
				expect( tokens.replaceTokens( data & versionToken(), "1.2.0", "abc1234", true ) ).toBe( data & "1.2.0" );
				expect( getTickCount() - start ).toBeLT( 5000 );
			} );
		} );
	}

	// The token text is built from parts so that no build can replace it in this file.
	private string function versionToken(){
		return "@build." & "version@";
	}

	private string function buildToken(){
		return "@build." & "number@";
	}
}
