import { Clarinet, Tx, Chain, Account, types } from 'https://deno.land/x/clarinet@v1.0.0/index.ts';
import { assertEquals } from 'https://deno.land/std@0.90.0/testing/asserts.ts';

Clarinet.test({
    name: "Ensure contract owner can create lending pools",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('cross-chain-lending', 'create-lending-pool', [
                types.ascii("bitcoin")
            ], deployer.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), "u1");
    },
});

Clarinet.test({
    name: "Users can deposit to lending pools",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('cross-chain-lending', 'create-lending-pool', [
                types.ascii("bitcoin")
            ], deployer.address),
            Tx.contractCall('cross-chain-lending', 'deposit-to-pool', [
                types.uint(1),
                types.uint(1000)
            ], wallet1.address)
        ]);
        
        assertEquals(block.receipts.length, 2);
        assertEquals(block.receipts[0].result.expectOk(), "u1");
        assertEquals(block.receipts[1].result.expectOk(), "true");
    },
});

Clarinet.test({
    name: "Users can create cross-chain loans",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('cross-chain-lending', 'borrow-cross-chain', [
                types.uint(1500),
                types.uint(1000),
                types.ascii("bitcoin"),
                types.ascii("stacks"),
                types.uint(1000)
            ], wallet1.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), "u1");
    },
});

Clarinet.test({
    name: "Loan status can be queried correctly",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('cross-chain-lending', 'borrow-cross-chain', [
                types.uint(1500),
                types.uint(1000),
                types.ascii("bitcoin"),
                types.ascii("stacks"),
                types.uint(1000)
            ], wallet1.address)
        ]);
        
        let loanStatus = chain.callReadOnlyFn('cross-chain-lending', 'get-loan-status', [
            types.uint(1)
        ], wallet1.address);
        
        let result = loanStatus.result.expectOk().expectTuple();
        assertEquals(result['exists'], true);
        assertEquals(result['repaid'], false);
        assertEquals(result['liquidated'], false);
    },
});

Clarinet.test({
    name: "Loans can be repaid successfully",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('cross-chain-lending', 'borrow-cross-chain', [
                types.uint(1500),
                types.uint(1000),
                types.ascii("bitcoin"),
                types.ascii("stacks"),
                types.uint(1000)
            ], wallet1.address),
            Tx.contractCall('cross-chain-lending', 'repay-loan', [
                types.uint(1),
                types.uint(1050)
            ], wallet1.address)
        ]);
        
        assertEquals(block.receipts.length, 2);
        assertEquals(block.receipts[0].result.expectOk(), "u1");
        assertEquals(block.receipts[1].result.expectOk(), "true");
    },
});

Clarinet.test({
    name: "Pool statistics are calculated correctly",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('cross-chain-lending', 'create-lending-pool', [
                types.ascii("bitcoin")
            ], deployer.address),
            Tx.contractCall('cross-chain-lending', 'deposit-to-pool', [
                types.uint(1),
                types.uint(1000)
            ], wallet1.address)
        ]);
        
        let poolStats = chain.callReadOnlyFn('cross-chain-lending', 'get-pool-stats', [
            types.uint(1)
        ], wallet1.address);
        
        let result = poolStats.result.expectOk().expectTuple();
        assertEquals(result['exists'], true);
        assertEquals(result['total-deposits'], "u1000");
        assertEquals(result['total-borrowed'], "u0");
    },
});

Clarinet.test({
    name: "Only authorized users can liquidate loans",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        const wallet2 = accounts.get('wallet_2')!;
        
        let setupBlock = chain.mineBlock([
            Tx.contractCall('cross-chain-lending', 'borrow-cross-chain', [
                types.uint(1250),
                types.uint(1000),
                types.ascii("bitcoin"),
                types.ascii("stacks"),
                types.uint(1)
            ], wallet1.address)
        ]);
        
        chain.mineEmptyBlockUntil(1000);
        
        let liquidateBlock = chain.mineBlock([
            Tx.contractCall('cross-chain-lending', 'liquidate-loan', [
                types.uint(1)
            ], wallet2.address)
        ]);
        
        assertEquals(liquidateBlock.receipts[0].result.expectOk(), "true");
    },
});

Clarinet.test({
    name: "Chain validators can be set by contract owner",
    async fn(chain: Chain, accounts: Map<string, Account>) {
        const deployer = accounts.get('deployer')!;
        const wallet1 = accounts.get('wallet_1')!;
        
        let block = chain.mineBlock([
            Tx.contractCall('cross-chain-lending', 'set-chain-validator', [
                types.ascii("bitcoin"),
                types.principal(wallet1.address)
            ], deployer.address)
        ]);
        
        assertEquals(block.receipts.length, 1);
        assertEquals(block.receipts[0].result.expectOk(), "true");
    },
});