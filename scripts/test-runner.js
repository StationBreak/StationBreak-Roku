const { execSync } = require('child_process');
const path = require('path');
const fs = require('fs');

try {
    console.log('Compiling BrighterScript files...');
    execSync('npx bsc', { stdio: 'inherit' });
    
    // Create test wrapper file that includes the core files
    const testWrapperContent = `
function main()
    ' Import the compiled CoreVersion function
    coreVersion = CoreVersion()
    
    if coreVersion = "0.0.0"
        print "PASS CoreVersion"
    else
        print "FAIL CoreVersion"
    end if
end function
`;
    
    const testWrapperPath = path.join(__dirname, '..', 'tests', 'core.test.brs');
    fs.writeFileSync(testWrapperPath, testWrapperContent);
    
    console.log('Running core tests with @rokucommunity/brs...');
    
    // Execute the test with @rokucommunity/brs
    const result = execSync('npx brs tests/core.test.brs', {
        cwd: path.join(__dirname, '..'),
        encoding: 'utf-8'
    });
    
    console.log(result);
    
    if (!result.includes('PASS CoreVersion')) {
        throw new Error('CoreVersion test failed');
    }
    
    // Test fnv1a64.json vector file
    const vectorFilePath = path.resolve(__dirname, '..', '..', 'stationbreaktv', 'docs', 'rules-format', 'vectors', 'fnv1a64.json');
    console.log(`Reading vector file: ${vectorFilePath}`);
    
    const vectorFileContent = fs.readFileSync(vectorFilePath, 'utf-8');
    const vectorData = JSON.parse(vectorFileContent);
    
    if (!Array.isArray(vectorData.vectors) || vectorData.vectors.length === 0) {
        throw new Error('Vector file does not contain a valid vectors array');
    }
    
    console.log('PASS fnv1a64 vector file validation');
    console.log('All tests passed!');
    process.exit(0);
} catch (error) {
    console.error('Test failed:', error.message);
    process.exit(1);
}
