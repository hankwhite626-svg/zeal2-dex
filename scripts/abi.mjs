import assert from 'node:assert/strict'
import fs from 'node:fs'
import solc from 'solc'
import sha from 'js-sha3'

const source='ZEAL2Interfaces.sol'
const content=fs.readFileSync('src/interfaces/'+source,'utf8')
const result=JSON.parse(solc.compile(JSON.stringify({language:'Solidity',sources:{[source]:{content}},
  settings:{outputSelection:{'*':{'*':['abi','evm.methodIdentifiers']}}}})))
assert(!result.errors?.some(e=>e.severity==='error'))
const outputs=result.contracts[source]
const counts={IPoolManager:20,IIndependentPool:11,IPOLManager:7,IPriceOracle:4}
const selectors=new Set()
const rows=['Contract\tSelector\tSignature']
const topics=new Set()
const directory='docs/integration-11.8/abi/'
const emit=(name,text)=>{
  if(process.argv[2]==='--write')fs.writeFileSync(directory+name,text)
  else assert.equal(fs.readFileSync(directory+name,'utf8'),text,name)
}
const type=x=>x.type.replace('tuple',x.components?'('+x.components.map(type).join(',')+')':'')
for(const [name,count] of Object.entries(counts)){
  const {abi,evm}=outputs[name]
  const functions=Object.entries(evm.methodIdentifiers)
  assert.equal(functions.length,count)
  for(const [sig,id] of functions){
    assert(!selectors.has(id))
    selectors.add(id)
    assert.equal(sha.keccak256(sig).slice(0,8),id)
    rows.push([name,'0x'+id,sig].join('\t'))
  }
  for(const item of abi.filter(x=>x.type==='event')){
    const sig=item.name+'('+item.inputs.map(type).join(',')+')'
    topics.add('0x'+sha.keccak256(sig)+'\t'+sig)
  }
  emit(name+'.json',JSON.stringify(abi,null,2)+'\n')
}
assert.equal(selectors.size,42)
assert(!outputs.IRouter)
assert.equal(topics.size,28)
emit('selectors.tsv',rows.join('\n')+'\n')
emit('events.tsv','Topic\tSignature\n'+[...topics].sort().join('\n')+'\n')
console.log('Integration 11.8 ABI verified: 42 distinct selectors and 28 event topics')
